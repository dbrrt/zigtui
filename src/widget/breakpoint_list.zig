//! `BreakpointList`: where a debugger stops, under which condition and how
//! often it did.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Breakpoint = struct {
    /// Such as `src/orders.zig:31`.
    place: []const u8,
    enabled: bool = true,
    condition: []const u8 = "",
    hits: u64 = 0,
    /// False when the debugger could not set it.
    set: bool = true,
};

pub const BreakpointList = struct {
    /// Turned on and off in place.
    points: []Breakpoint = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    enabled_style: Style = Style.default.withFg(.red),
    disabled_style: Style = Style.default.withDim(),
    condition_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { toggled: usize, toggled_all, edit: usize, remove: usize, open: usize };

    /// What was done or asked for, once.
    pub fn takeRequest(self: *BreakpointList) ?Request {
        return rows.take(&self.request);
    }

    /// Space turns one on or off and `a` all, `e` asks for a condition,
    /// Delete removes one and Enter goes to the code.
    pub fn handleKey(self: *BreakpointList, key: Key, area: Rect) bool {
        const n = self.points.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.matches(' ', .{})) {
            self.toggle(at);
        } else if (key.matches('a', .{})) {
            var any = false;
            for (self.points) |point| any = any or point.enabled;
            for (self.points) |*point| point.enabled = !any;
            self.request = .toggled_all;
        } else if (key.matches('e', .{})) {
            self.request = .{ .edit = at };
        } else if (key.is(.delete)) {
            self.request = .{ .remove = at };
        } else if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    fn toggle(self: *BreakpointList, i: usize) void {
        self.points[i].enabled = !self.points[i].enabled;
        self.request = .{ .toggled = i };
    }

    /// A click on the dot turns one on or off, and a double click goes to
    /// the code.
    pub fn handleMouse(self: *BreakpointList, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, self.points.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (event.col < area.x + 2) self.toggle(row) else if (event.clicks == 2) {
                self.request = .{ .open = row };
            },
        }
        return true;
    }

    pub fn render(self: BreakpointList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.points.len == 0) return;
        buf.fill(area, " ", self.style);
        const places = rows.widest(self.points, "place", area.width / 2);
        var it = rows.visible(self, self.points.len, area);
        while (it.next()) |row| {
            const point = self.points[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.points.len - 1), buf);
            const st = if (point.enabled) base else self.disabled_style.over(base);
            var rest = rows.left(row.rect, if (!point.set) "! " else if (!point.enabled) "○ " else if (point.condition.len > 0) "◆ " else "● ", (if (point.enabled) self.enabled_style else self.disabled_style).over(base), buf);
            rest = rows.column(rest, point.place, places, st, buf);
            if (!point.set) {
                rows.cut(rest, "not set, there is no code here", self.disabled_style.over(base), buf);
                continue;
            }
            if (point.hits > 0) rest = rows.rightFmt(rest, 0, "{d}×", .{point.hits}, self.disabled_style.over(base), buf);
            if (point.condition.len > 0) rows.cut(rows.left(rest, "if ", self.disabled_style.over(base), buf), point.condition, self.condition_style.over(st), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "turning points on and off" {
    var points = [_]Breakpoint{ .{ .place = "a.zig:3", .hits = 2 }, .{ .place = "b.zig:14", .condition = "table == 7" } };
    var list: BreakpointList = .{ .points = &points };
    const area: Rect = .init(0, 0, 28, 2);
    _ = list.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expectEqual(BreakpointList.Request{ .toggled = 0 }, list.takeRequest().?);
    try expectRender(testing.allocator, 28, 2, list, "○ a.zig:3                 2×\n◆ b.zig:14 if table == 7");
    _ = list.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expect(!points[1].enabled);
    _ = list.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expect(points[0].enabled);
}
