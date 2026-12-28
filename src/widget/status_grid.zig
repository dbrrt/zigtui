//! `StatusGrid`: one mark per host or check, colored by how it does.

const Level = @import("badge.zig").Level;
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

pub const StatusItem = struct {
    name: []const u8,
    level: Level = .success,
    /// Such as what is wrong.
    detail: []const u8 = "",
};

pub const StatusGrid = struct {
    items: []const StatusItem,
    selected: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    /// One sign for all items. Without it each level has its own, so that
    /// they can be told apart without color.
    symbol: ?[]const u8 = null,
    cell_width: u16 = 2,
    /// The name and the detail of the selected item, in the last row.
    show_detail: bool = true,
    selected_style: Style = Style.default.withReverse(),
    label_style: Style = Style.default.withBold(),
    detail_style: Style = Style.default.withDim(),

    fn signOf(level: Level) []const u8 {
        return switch (level) {
            .neutral => "□",
            .info => "◆",
            .success => "■",
            .warning => "▲",
            .danger => "✗",
        };
    }

    fn perRow(self: *const StatusGrid, area: Rect) usize {
        return @max(area.width / @max(self.cell_width, 1), 1);
    }

    fn gridHeight(self: *const StatusGrid, area: Rect) u16 {
        return if (self.show_detail and area.height > 1) area.height - 1 else area.height;
    }

    fn view(self: *const StatusGrid, area: Rect) Viewport {
        const n = self.perRow(area);
        return .{ .total = (self.items.len + n - 1) / n, .height = self.gridHeight(area), .offset = self.offset };
    }

    /// How many items are at a level.
    pub fn count(self: StatusGrid, level: Level) usize {
        var n: usize = 0;
        for (self.items) |item| n += @intFromBool(item.level == level);
        return n;
    }

    /// Arrows, Home and End move, and n goes to the next item that is at
    /// warning or danger. Returns whether the key was consumed.
    pub fn handleKey(self: *StatusGrid, key: Key, area: Rect) bool {
        if (!self.focused or self.items.len == 0 or key.mods.ctrl or key.mods.alt) return false;
        const n = self.perRow(area);
        const last = self.items.len - 1;
        const at = @min(self.selected, last);
        self.selected = switch (key.code) {
            .left => at -| 1,
            .right => @min(at + 1, last),
            .up => if (at >= n) at - n else at,
            .down => if (at + n <= last) at + n else at,
            .home => 0,
            .end => last,
            .char => |c| blk: {
                if (c != 'n') return false;
                for (1..self.items.len + 1) |i| {
                    const next = (at + i) % self.items.len;
                    if (self.items[next].level == .warning or self.items[next].level == .danger) break :blk next;
                }
                break :blk at;
            },
            else => return false,
        };
        self.offset = self.view(area).reveal(self.selected / n);
        return true;
    }

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *StatusGrid, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        const column = (event.col - area.x) / @max(self.cell_width, 1);
        if (!event.isLeft(.press) or event.row - area.y >= self.gridHeight(area) or column >= self.perRow(area)) return false;
        const i = (self.offset +| (event.row - area.y)) *| self.perRow(area) +| column;
        if (i >= self.items.len) return false;
        self.selected = i;
        return true;
    }

    pub fn render(self: StatusGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const n = self.perRow(area);
        for (0..self.gridHeight(area)) |row| {
            for (0..n) |column| {
                const i = (self.offset +| row) *| n +| column;
                if (i >= self.items.len) break;
                const x = area.x + @as(u16, @intCast(column)) * self.cell_width;
                const level = self.items[i].level;
                const color = Style.default.withFg(level.color());
                const st = if (self.focused and i == self.selected) self.selected_style.over(color) else color;
                _ = buf.setString(x, area.y + @as(u16, @intCast(row)), self.symbol orelse signOf(level), area.right() - x, st);
            }
        }
        if (self.gridHeight(area) == area.height or self.selected >= self.items.len) return;
        const item = self.items[self.selected];
        const x = buf.setString(area.x, area.bottom() - 1, item.name, area.width, self.label_style.withFg(item.level.color()));
        if (x + 1 < area.right()) _ = buf.setString(x + 1, area.bottom() - 1, item.detail, area.right() - x - 1, self.detail_style);
    }
};

test "a grid of checks" {
    const testing = std.testing;
    var grid: StatusGrid = .{ .items = &.{ .{ .name = "oven" }, .{ .name = "fridge" }, .{ .name = "till", .level = .danger, .detail = "no paper" }, .{ .name = "door" } }, .focused = true };
    const area: Rect = .init(0, 0, 14, 3);
    try @import("../testing.zig").expectRender(testing.allocator, 6, 3, grid, "■ ■ ✗\n■\noven");
    _ = grid.handleKey(.{ .code = .{ .char = 'n' } }, area);
    try testing.expectEqual(2, grid.selected);
    try @import("../testing.zig").expectRender(testing.allocator, 14, 2, grid, "■ ■ ✗ ■\ntill no paper");
    const narrow: Rect = .init(0, 0, 4, 2);
    grid.selected = 0;
    _ = grid.handleKey(.{ .code = .down }, narrow);
    try testing.expectEqual(2, grid.selected);
    try testing.expectEqual(1, grid.offset);
    try testing.expect(grid.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, narrow));
    try testing.expectEqual(3, grid.selected);
    try testing.expectEqual(1, grid.count(.danger));
}
