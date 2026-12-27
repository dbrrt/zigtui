//! `Image`: a picture from half blocks, two pixels to a cell.
//!
//! The pixels come from you. There is no decoder for image files.

const pixels = @import("../pixels.zig");
const Color = style_mod.Color;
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

pub const Image = struct {
    /// Row by row, `width * height` of them.
    pixels: []const Color.Rgb,
    width: u32,
    height: u32,
    /// `contain` keeps the shape and leaves the rest of the area alone.
    fit: enum { contain, stretch } = .contain,

    /// The part of the area that is drawn on.
    pub fn imageArea(self: Image, area: Rect) Rect {
        if (area.isEmpty() or self.width == 0 or self.height == 0) return .{};
        if (self.fit == .stretch) return area;
        const w: u64 = area.width;
        const h: u64 = @as(u64, area.height) * 2;
        // The side that is tighter decides.
        const by_width = w * self.height <= h * self.width;
        const out_w = if (by_width) w else @max(h * self.width / self.height, 1);
        const out_h = if (by_width) @max(w * self.height / self.width, 1) else h;
        const cw: u16 = @intCast(out_w);
        const ch: u16 = @intCast((out_h + 1) / 2);
        return .init(area.x + (area.width - cw) / 2, area.y + (area.height - ch) / 2, cw, ch);
    }

    pub fn render(self: Image, area: Rect, buf: *Buffer) void {
        if (self.pixels.len < @as(usize, self.width) * self.height) return;
        const out = self.imageArea(area);
        if (out.isEmpty()) return;
        const rows = @as(u32, out.height) * 2;
        for (0..out.height) |y| {
            for (0..out.width) |x| {
                const top = self.average(@intCast(x), @intCast(y * 2), out.width, rows);
                const bottom = self.average(@intCast(x), @intCast(y * 2 + 1), out.width, rows);
                pixels.draw(buf, out.x + @as(u16, @intCast(x)), out.y + @as(u16, @intCast(y)), .{ .rgb = top }, .{ .rgb = bottom });
            }
        }
    }

    /// The mean of the pixels that end up as one, so that thin lines do not
    /// drop out of a large picture.
    fn average(self: Image, x: u32, y: u32, columns: u32, rows: u32) Color.Rgb {
        const x0 = @as(u64, x) * self.width / columns;
        const x1 = @max(@as(u64, x + 1) * self.width / columns, x0 + 1);
        const y0 = @as(u64, y) * self.height / rows;
        const y1 = @max(@as(u64, y + 1) * self.height / rows, y0 + 1);
        var sum: [3]u64 = .{ 0, 0, 0 };
        for (@intCast(y0)..@intCast(y1)) |py| {
            for (self.pixels[py * self.width ..][@intCast(x0)..@intCast(x1)]) |p| {
                sum[0] += p.r;
                sum[1] += p.g;
                sum[2] += p.b;
            }
        }
        const n = (x1 - x0) * (y1 - y0);
        return .{ .r = @intCast(sum[0] / n), .g = @intCast(sum[1] / n), .b = @intCast(sum[2] / n) };
    }
};

test "a picture keeps its shape and averages" {
    const testing = std.testing;
    const black: Color.Rgb = .{ .r = 0, .g = 0, .b = 0 };
    const white: Color.Rgb = .{ .r = 255, .g = 255, .b = 255 };
    const image: Image = .{ .pixels = &.{ black, white, white, black, white, white, white, white }, .width = 4, .height = 2 };
    try testing.expectEqual(Rect.init(0, 1, 8, 2), image.imageArea(.init(0, 0, 8, 4)));
    try testing.expectEqual(Rect.init(3, 0, 4, 1), image.imageArea(.init(0, 0, 10, 1)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 2, 1));
    defer buf.deinit();
    (Image{ .pixels = image.pixels, .width = 4, .height = 2, .fit = .stretch }).render(buf.area, &buf);
    try testing.expectEqual(127, buf.getCell(0, 0).style.fg.rgb.r);
    try testing.expectEqual(255, buf.getCell(0, 0).style.bg.rgb.r);
    (Image{ .pixels = &.{}, .width = 4, .height = 2 }).render(buf.area, &buf);
    for (0..5) |w| for (0..4) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        image.render(small.area, &small);
    };
}
