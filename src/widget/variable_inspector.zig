//! `VariableInspector`: values of a paused program as a tree, with what
//! changed since the last step marked.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Variable = struct {
    name: []const u8,
    value: []const u8 = "",
    type: []const u8 = "",
    /// How deep it is, 0 for the outermost.
    depth: u16 = 0,
    /// Whether its parts can be shown. Null when it has none. The parts are
    /// the next variables, one deeper.
    is_open: ?bool = null,
    changed: bool = false,
};

pub const VariableInspector = struct {
    /// Only those that are shown, as a tree from the top down.
    variables: []const Variable = &.{},
    selected: usize = 0,
    offset: usize = 0,
    toggled: ?usize = null,
    edited: ?usize = null,
    show_types: bool = true,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    type_style: Style = Style.default.withDim(),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The variable to open or close, once. The caller changes the list, so
    /// that values are read only when they are looked at.
    pub fn takeToggled(self: *VariableInspector) ?usize {
        return rows.take(&self.toggled);
    }

    /// The variable to change, once.
    pub fn takeEdited(self: *VariableInspector) ?usize {
        return rows.take(&self.edited);
    }

    /// Right and Left open and close, and Left on a part goes to what it is
    /// in. Enter asks to change a value.
    pub fn handleKey(self: *VariableInspector, key: Key, area: Rect) bool {
        const n = self.variables.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        const variable = self.variables[at];
        if (key.is(.enter)) {
            if (variable.is_open != null) self.toggled = at else self.edited = at;
        } else if (key.is(.right)) {
            if (variable.is_open != false) return false;
            self.toggled = at;
        } else if (key.is(.left)) {
            if (variable.is_open == true) {
                self.toggled = at;
                return true;
            }
            var to = at;
            while (to > 0 and self.variables[to].depth >= variable.depth) to -= 1;
            if (self.variables[to].depth >= variable.depth) return false;
            self.selected = to;
            self.offset = rows.viewport(self, n, area.height).reveal(to);
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, and opens or closes at the sign before the name. A
    /// double click asks to change a value.
    pub fn handleMouse(self: *VariableInspector, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, self.variables.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| {
                const variable = self.variables[row];
                const x = area.x +| variable.depth *| 2;
                if (variable.is_open != null and (event.clicks == 2 or (event.col >= x and event.col < x +| 2))) {
                    self.toggled = row;
                } else if (event.clicks == 2) self.edited = row;
            },
        }
        return true;
    }

    pub fn render(self: VariableInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.variables.len == 0) return;
        buf.fill(area, " ", self.style);
        var it = rows.visible(self, self.variables.len, area);
        while (it.next()) |row| {
            const variable = self.variables[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.variables.len - 1), buf);
            var rest = rows.skip(row.rect, variable.depth *| 2);
            const sign = if (variable.is_open) |open| (if (open) "▾ " else "▸ ") else "  ";
            rest = rows.left(rest, sign, base, buf);
            if (self.show_types) rest = rows.right(rest, variable.type, @min(text.width(variable.name) +| text.width(variable.value) +| 3, 24), self.type_style.over(base), buf);
            rest = rows.left(rest, variable.name, self.name_style.over(base), buf);
            if (variable.value.len == 0) continue;
            rest = rows.left(rest, " = ", self.type_style.over(base), buf);
            if (variable.changed) rest = rows.left(rest, "● ", self.changed_style.over(base), buf);
            rows.cut(rest, variable.value, if (variable.changed) self.changed_style.over(base) else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "opening is asked for, and Left goes up" {
    var inspector: VariableInspector = .{ .selected = 2, .variables = &.{
        .{ .name = "order", .type = "Order", .is_open = true },
        .{ .name = "table", .value = "7", .type = "u8", .depth = 1, .changed = true },
        .{ .name = "soup", .value = "null", .depth = 1 },
        .{ .name = "menu", .is_open = false },
    } };
    const area: Rect = .init(0, 0, 24, 4);
    try expectRender(testing.allocator, 24, 4, inspector,
        \\▾ order            Order
        \\    table = ● 7       u8
        \\    soup = null
        \\▸ menu
    );
    _ = inspector.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(0, inspector.selected);
    _ = inspector.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(0, inspector.takeToggled());
    _ = inspector.handleMouse(.{ .col = 0, .row = 3, .button = .left, .action = .press }, area);
    try testing.expectEqual(3, inspector.takeToggled());
}
