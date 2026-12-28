//! `PropertyGrid`: names with a value each, edited in the way that suits it.
//!
//! The values live in your model. The grid changes them through pointers.

const TextInput = @import("text_input.zig").TextInput;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Property = struct {
    name: []const u8,
    value: Value,
    /// Shown under the grid while it is selected.
    help: []const u8 = "",

    pub const Value = union(enum) {
        /// Only shown.
        fixed: []const u8,
        text: *TextInput,
        flag: *bool,
        number: Number,
        choice: Choice,
        /// Starts a group. It cannot be selected.
        heading,
    };

    pub const Number = struct {
        value: *i64,
        min: i64 = std.math.minInt(i64),
        max: i64 = std.math.maxInt(i64),
        step: i64 = 1,
        unit: []const u8 = "",
    };

    pub const Choice = struct { selected: *usize, options: []const []const u8 };
};

pub const PropertyGrid = struct {
    properties: []const Property,
    selected: usize = 0,
    offset: usize = 0,
    /// Typing into a text.
    editing: bool = false,
    focused: bool = false,
    name_width: u16 = 16,
    show_help: bool = true,
    label_style: Style = .{},
    value_style: Style = Style.default.withFg(.blue),
    heading_style: Style = Style.default.withBold(),
    disabled_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    input_style: Style = Style.default.withUnderline(),
    help_style: Style = Style.default.withDim(),

    fn canSelect(self: *const PropertyGrid, i: usize) bool {
        return i < self.properties.len and self.properties[i].value != .heading;
    }

    /// The selected property. A heading passes it on to the next one.
    fn current(self: *const PropertyGrid) ?usize {
        var i = self.selected;
        while (i < self.properties.len) : (i += 1) if (self.canSelect(i)) return i;
        i = @min(self.selected, self.properties.len);
        while (i > 0) {
            i -= 1;
            if (self.canSelect(i)) return i;
        }
        return null;
    }

    fn body(self: *const PropertyGrid, area: Rect) Rect {
        const used: u16 = if (self.show_help and area.height > 3) 1 else 0;
        return .init(area.x, area.y, area.width, area.height - used);
    }

    fn move(self: *PropertyGrid, by: Viewport.Move, height: u16) void {
        const at = self.current() orelse return;
        var to = (Viewport{ .total = self.properties.len, .height = height }).moved(at, by);
        // Off a heading, on in the same direction, or back at the end.
        const down = to > at;
        while (!self.canSelect(to)) {
            if (down) {
                if (to + 1 >= self.properties.len) return;
                to += 1;
            } else {
                if (to == 0) return;
                to -= 1;
            }
        }
        self.selected = to;
    }

    fn change(self: *PropertyGrid, i: usize, up: bool) bool {
        switch (self.properties[i].value) {
            .flag => |flag| flag.* = up,
            .number => |n| n.value.* = std.math.clamp(if (up) n.value.* +| n.step else n.value.* -| n.step, n.min, n.max),
            .choice => |choice| choice.selected.* = if (up) @min(choice.selected.* +| 1, choice.options.len -| 1) else choice.selected.* -| 1,
            else => return false,
        }
        return true;
    }

    /// Up, Down and paging go through the properties, Left and Right change
    /// the value. Enter flips a flag, takes the next choice, or starts and
    /// ends typing. Returns whether the key was consumed.
    pub fn handleKey(self: *PropertyGrid, key: Key, area: Rect) !bool {
        if (!self.focused) return false;
        const i = self.current() orelse return false;
        self.selected = i;
        const value = self.properties[i].value;
        if (self.editing and value == .text) {
            if (key.is(.enter) or key.is(.escape) or key.is(.tab)) {
                self.editing = false;
                return !key.is(.tab);
            }
            value.text.focused = true;
            return value.text.handleKey(key);
        }
        self.editing = false;
        if (key.mods.ctrl or key.mods.alt) return false;
        if (key.is(.left) or key.is(.right)) return self.change(i, key.is(.right));
        if (key.is(.enter) or key.matches(' ', .{})) {
            switch (value) {
                .text => self.editing = true,
                .flag => |flag| flag.* = !flag.*,
                .choice => |choice| choice.selected.* = if (choice.selected.* +| 1 < choice.options.len) choice.selected.* + 1 else 0,
                else => return false,
            }
            return true;
        }
        const height = self.body(area).height;
        self.move(Viewport.Move.fromKey(key) orelse return false, height);
        self.offset = (Viewport{ .total = self.properties.len, .height = height, .offset = self.offset }).reveal(self.selected);
        // The heading of the first one comes along.
        if (self.selected == 1 and self.offset == 1 and height > 1) self.offset = 0;
        return true;
    }

    /// A left press selects, and one on the value of the selected property
    /// changes it as Enter does. The wheel scrolls. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *PropertyGrid, event: MouseEvent, area: Rect) bool {
        const inside = self.body(area);
        if (!inside.contains(event.position())) return false;
        const view: Viewport = .{ .total = self.properties.len, .height = inside.height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = view.rowAt(inside, event.position()) orelse return false;
        if (!self.canSelect(row)) return false;
        const again = row == self.selected;
        self.selected = row;
        self.editing = false;
        if (!again or event.col < area.x + @min(self.name_width +| 1, area.width)) return true;
        switch (self.properties[row].value) {
            .text => self.editing = true,
            .flag => |flag| flag.* = !flag.*,
            .choice => |choice| choice.selected.* = if (choice.selected.* +| 1 < choice.options.len) choice.selected.* + 1 else 0,
            else => {},
        }
        return true;
    }

    fn valueArea(self: *const PropertyGrid, area: Rect, row: usize) Rect {
        const inside = self.body(area);
        const gutter = @min(self.name_width +| 1, inside.width);
        if (row < self.offset or row - self.offset >= inside.height) return .{};
        return .init(inside.x + gutter, inside.y + @as(u16, @intCast(row - self.offset)), inside.width - gutter, 1);
    }

    pub fn cursorPosition(self: *const PropertyGrid, area: Rect) ?geometry.Position {
        if (!self.focused or !self.editing) return null;
        const i = self.current() orelse return null;
        if (self.properties[i].value != .text) return null;
        return self.properties[i].value.text.cursorPosition(self.valueArea(area, i));
    }

    pub fn render(self: PropertyGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const inside = self.body(area);
        const at = self.current();
        for (0..inside.height) |k| {
            const i = self.offset +| k;
            if (i >= self.properties.len) break;
            const property = self.properties[i];
            const row: Rect = .init(inside.x, inside.y + @as(u16, @intCast(k)), inside.width, 1);
            if (property.value == .heading) {
                (Content{ .text = property.name }).draw(row, buf, self.heading_style, .left, "…");
                continue;
            }
            const on_cursor = self.focused and i == at;
            const name: Rect = .init(row.x, row.y, @min(self.name_width, row.width), 1);
            const name_style = if (on_cursor) self.selected_style else self.label_style;
            if (on_cursor) buf.fill(name, " ", name_style);
            (Content{ .text = property.name }).draw(name, buf, name_style, .left, "…");
            self.renderValue(property.value, self.valueArea(area, i), on_cursor and self.editing, buf);
        }
        if (inside.height < area.height) if (at) |i|
            (Content{ .text = self.properties[i].help }).draw(.init(area.x, inside.bottom(), area.width, 1), buf, self.help_style, .left, "…");
    }

    fn renderValue(self: PropertyGrid, value: Property.Value, area: Rect, editing: bool, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var scratch: [96]u8 = undefined;
        const shown: []const u8 = switch (value) {
            .heading => return,
            .fixed => |s| s,
            .flag => |flag| if (flag.*) "[x] on" else "[ ] off",
            .number => |n| std.fmt.bufPrint(&scratch, "{d} {s}", .{ n.value.*, n.unit[0..@min(n.unit.len, 48)] }) catch unreachable,
            .choice => |choice| if (choice.selected.* < choice.options.len)
                std.fmt.bufPrint(&scratch, "‹ {s} ›", .{choice.options[choice.selected.*]}) catch choice.options[choice.selected.*]
            else
                "‹ ›",
            .text => |input| {
                input.focused = editing;
                if (editing) input.scrollToCursor(area.width) else input.offset = 0;
                var own = input.*;
                own.style = if (editing) self.input_style else self.value_style;
                own.render(area, buf);
                return;
            },
        };
        (Content{ .text = shown }).draw(area, buf, if (value == .fixed) self.disabled_style else self.value_style, .left, "…");
    }
};

test "each kind of value has its editor" {
    const testing = std.testing;
    var name: TextInput = .init(testing.allocator);
    defer name.deinit();
    try name.setText("Kim");
    var open = false;
    var seats: i64 = 4;
    var size: usize = 0;
    var grid: PropertyGrid = .{
        .properties = &.{
            .{ .name = "Table", .value = .heading },
            .{ .name = "Name", .value = .{ .text = &name }, .help = "Who booked" },
            .{ .name = "Open", .value = .{ .flag = &open } },
            .{ .name = "More", .value = .heading },
            .{ .name = "Seats", .value = .{ .number = .{ .value = &seats, .max = 5, .unit = "people" } } },
            .{ .name = "Size", .value = .{ .choice = .{ .selected = &size, .options = &.{ "S", "M" } } } },
            .{ .name = "Id", .value = .{ .fixed = "42" } },
        },
        .name_width = 6,
        .focused = true,
    };
    const area: Rect = .init(0, 0, 18, 8);
    const Step = struct { Key.Code, bool };
    for ([_]Step{
        .{ .enter, true }, .{ .{ .char = 'o' }, true }, .{ .enter, true }, .{ .down, true }, .{ .enter, true },
        .{ .down, true },  .{ .right, true },           .{ .right, true }, .{ .down, true }, .{ .enter, true },
        .{ .down, true },  .{ .right, false },          .{ .home, true },
    }) |step| try testing.expectEqual(step[1], try grid.handleKey(.{ .code = step[0] }, area));
    try testing.expectEqualStrings("Kimo", name.text());
    try testing.expect(open);
    try testing.expectEqual(5, seats);
    try testing.expectEqual(1, size);
    try testing.expectEqual(6, grid.selected);
    grid.selected = 0;
    try @import("../testing.zig").expectRender(testing.allocator, 18, 8, grid,
        \\Table
        \\Name   Kimo
        \\Open   [x] on
        \\More
        \\Seats  5 people
        \\Size   ‹ M ›
        \\Id     42
        \\Who booked
    );
    const press: MouseEvent = .{ .col = 9, .row = 2, .button = .left, .action = .press };
    _ = grid.handleMouse(press, area);
    try testing.expect(open);
    _ = grid.handleMouse(press, area);
    try testing.expect(!open);
    grid.properties = &.{};
    try testing.expect(!try grid.handleKey(.{ .code = .down }, area));
}
