//! `MemoryMap`: what a range of memory is used for, as one long bar broken
//! into rows, with the regions named below.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const MemoryRegion = struct {
    name: []const u8,
    start: u64,
    size: u64,
    color: style_mod.Color = .default,
};

pub const MemoryMap = struct {
    /// In order, and not overlapping. What is between them is free.
    regions: []const MemoryRegion = &.{},
    start: u64 = 0,
    size: u64 = 0,
    selected: usize = 0,
    /// Rows of the bar. The names take the rest.
    bar_height: u16 = 2,
    focused: bool = true,
    style: Style = .{},
    free_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Neighbors differ in more than their color.
    const fills = [_][]const u8{ "█", "▓", "▒" };

    fn barArea(self: MemoryMap, area: Rect) Rect {
        return .init(area.x, area.y, area.width, @min(@max(self.bar_height, 1), area.height));
    }

    /// The address at the start of a cell of the bar.
    fn addressAt(self: MemoryMap, cell: u64, cells: u64) u64 {
        return self.start +| @as(u64, @intCast(@as(u128, self.size) * cell / cells));
    }

    fn regionAt(self: MemoryMap, from: u64, to: u64) ?usize {
        for (self.regions, 0..) |region, i| {
            if (region.start < @max(to, from +| 1) and region.start +| region.size > from) return i;
        }
        return null;
    }

    /// Up, Down, Left and Right go from region to region.
    pub fn handleKey(self: *MemoryMap, key: Key) bool {
        if (!self.focused or self.regions.len == 0) return false;
        const at = @min(self.selected, self.regions.len - 1);
        self.selected = switch (key.code) {
            .left, .up => at -| 1,
            .right, .down => @min(at + 1, self.regions.len - 1),
            .home => 0,
            .end => self.regions.len - 1,
            else => return false,
        };
        return true;
    }

    /// A click selects a region, in the bar or by its name.
    pub fn handleMouse(self: *MemoryMap, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        const strip = self.barArea(area);
        if (strip.contains(event.position())) {
            const cells = strip.area();
            const cell = @as(u64, event.row - strip.y) * strip.width + event.col - strip.x;
            self.selected = self.regionAt(self.addressAt(cell, cells), self.addressAt(cell + 1, cells)) orelse return false;
            return true;
        }
        const v = self.names(area);
        self.selected = v.rowAt(rows.below(area, strip.height), event.position()) orelse return false;
        return true;
    }

    fn names(self: MemoryMap, area: Rect) rows.Viewport {
        const v: rows.Viewport = .{ .total = self.regions.len, .height = area.height - self.barArea(area).height, .offset = 0 };
        return .{ .total = v.total, .height = v.height, .offset = v.reveal(@min(self.selected, v.total -| 1)) };
    }

    pub fn render(self: MemoryMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const strip = self.barArea(area);
        const cells: u64 = strip.area();
        const current = @min(self.selected, self.regions.len -| 1);
        for (0..strip.height) |y| for (0..strip.width) |x| {
            const cell = y * strip.width + x;
            const spot: Rect = .init(strip.x + @as(u16, @intCast(x)), strip.y + @as(u16, @intCast(y)), 1, 1);
            const i = self.regionAt(self.addressAt(cell, cells), self.addressAt(cell + 1, cells)) orelse {
                buf.fill(spot, "·", self.free_style.over(self.style));
                continue;
            };
            buf.fill(spot, fills[i % fills.len], Style.default.withFg(self.regions[i].color).over(self.style));
        };

        const below = rows.below(area, strip.height);
        const v = self.names(area);
        const width = rows.widest(self.regions, "name", area.width / 2);
        for (v.offset..@min(v.offset + v.height, v.total), 0..) |i, k| {
            const region = self.regions[i];
            const base = rows.start(self, rows.rowRect(below, k), i == current, buf);
            var rest = rows.left(rows.rowRect(below, k), fills[i % fills.len], Style.default.withFg(region.color).over(base), buf);
            rest = rows.column(rows.skip(rest, 1), region.name, width, base, buf);
            var scratch: [32]u8 = undefined;
            rest = rows.right(rest, format.size(region.size, &scratch), 0, base, buf);
            _ = rows.leftFmt(rest, "0x{x:0>8}", .{region.start}, self.meta_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "regions in the bar and by name" {
    var map: MemoryMap = .{ .size = 1000, .bar_height = 1, .regions = &.{
        .{ .name = "code", .start = 0, .size = 200 },
        .{ .name = "stack", .start = 800, .size = 200 },
    } };
    try expectRender(testing.allocator, 30, 3, map,
        \\██████··················▓▓▓▓▓▓
        \\█ code  0x00000000       200 B
        \\▓ stack 0x00000320       200 B
    );
    const area: Rect = .init(0, 0, 30, 3);
    try testing.expect(map.handleMouse(.{ .col = 29, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, map.selected);
    try testing.expect(!map.handleMouse(.{ .col = 12, .row = 0, .button = .left, .action = .press }, area));
}
