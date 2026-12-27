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
