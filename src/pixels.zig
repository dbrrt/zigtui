//! Two pixels per cell, one above the other, from the half-block characters.
//! They are about square.

const std = @import("std");
const Buffer = @import("buffer.zig").Buffer;
const Color = @import("style.zig").Color;

/// Draws the two pixels of a cell. Null leaves the background there.
pub fn draw(buf: *Buffer, x: u16, y: u16, top: ?Color, bottom: ?Color) void {
    if (top) |t| {
        if (bottom) |b| {
            const same = t.eql(b);
            _ = buf.setCell(x, y, if (same) "█" else "▀", .{ .fg = t, .bg = if (same) .default else b });
        } else _ = buf.setCell(x, y, "▀", .{ .fg = t });
    } else if (bottom) |b| _ = buf.setCell(x, y, "▄", .{ .fg = b });
}

/// The block symbol for a `2×3` sub-cell mask (bit 0 = top-left, bit 1 =
/// top-right, bit 2 = middle-left, bit 3 = middle-right, bit 4 = bottom-left,
/// bit 5 = bottom-right).
pub fn sextant(mask: u6) []const u8 {
    return sextant_table[mask];
}

const sextant_table: [64][]const u8 = blk: {
    var table: [64][]const u8 = undefined;
    for (0..64) |m| {
        const cp: u21 = switch (m) {
            0 => ' ',
            21 => '▌',
            42 => '▐',
            63 => '█',
            1...20 => 0x1fb00 + m - 1,
            22...41 => 0x1fb00 + m - 2,
            43...62 => 0x1fb00 + m - 3,
            else => unreachable,
        };
        var tmp: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &tmp) catch unreachable;
        const copy: [n]u8 = tmp[0..n].*;
        table[m] = &copy;
    }
    break :blk table;
};

test "one cell holds two pixels" {
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 4, 1));
    defer buf.deinit();
    draw(&buf, 0, 0, .red, .blue);
    draw(&buf, 1, 0, null, .blue);
    draw(&buf, 2, 0, .red, .red);
    draw(&buf, 3, 0, null, null);
    for ([_][]const u8{ "▀", "▄", "█", " " }, 0..) |symbol, x|
        try std.testing.expectEqualStrings(symbol, buf.getCell(@intCast(x), 0).bytes());
    try std.testing.expect(buf.getCell(0, 0).style.bg.eql(.blue));
}

test "sextant masks cover space, half blocks, full block and 1FB00..1FB3B" {
    try std.testing.expectEqualStrings(" ", sextant(0));
    try std.testing.expectEqualStrings("🬀", sextant(0b000001));
    try std.testing.expectEqualStrings("▌", sextant(0b010101));
    try std.testing.expectEqualStrings("▐", sextant(0b101010));
    try std.testing.expectEqualStrings("🬻", sextant(0b111110));
    try std.testing.expectEqualStrings("█", sextant(0b111111));
}
