//! Bars with ends between cells, from the eighth-block characters.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Direction = enum { up, right };

const up = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };
const right = [_][]const u8{ " ", "▏", "▎", "▍", "▌", "▋", "▊", "▉", "█" };

/// Fills `lane`, one cell thick, between two distances from its bottom or
/// left end, in eighths of a cell.
pub fn draw(buf: *Buffer, lane: Rect, direction: Direction, from: u32, to: u32, style: Style) void {
    const cells = if (direction == .up) lane.height else lane.width;
    const symbols = if (direction == .up) &up else &right;
    var i = from / 8;
    while (i < cells and i * 8 < to) : (i += 1) {
        const start = @max(from, i * 8) - i * 8;
        const end = @min(to, i * 8 + 8) - i * 8;
        // Blocks only grow from the bottom or the left. One at the other
        // side is the rest of the cell, with its colors swapped.
        var st = style;
        const level = if (start > 0 and end == 8) blk: {
            st.mods.reverse = !st.mods.reverse;
            break :blk start;
        } else end;
        const n: u16 = @intCast(i);
        const pos: geometry.Position = if (direction == .up)
            .{ .x = lane.x, .y = lane.bottom() - 1 - n }
        else
            .{ .x = lane.x + n, .y = lane.y };
        _ = buf.setCell(pos.x, pos.y, symbols[level], st);
    }
}

/// `value / total` of `length`, at most all of it.
pub fn scale(value: u64, total: u64, length: u32) u32 {
    if (total == 0) return 0;
    return @intCast(@min(length, @as(u128, value) * length / total));
}

test "a bar can start and end inside a cell" {
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 4, 1));
    defer buf.deinit();
    draw(&buf, buf.area, .right, 4, 26, .{});
    try std.testing.expectEqualStrings("▌", buf.getCell(0, 0).bytes());
    try std.testing.expect(buf.getCell(0, 0).style.mods.reverse);
    try std.testing.expectEqualStrings("█", buf.getCell(2, 0).bytes());
    try std.testing.expectEqualStrings("▎", buf.getCell(3, 0).bytes());
    draw(&buf, buf.area, .right, 0, 999, .{});
    try std.testing.expectEqual(16, scale(std.math.maxInt(u64), std.math.maxInt(u64), 16));
}
