//! `Canvas` and `Chart`: sub-cell plotting with braille characters.
//!
//! Each terminal cell holds a 2×4 grid of braille dots, so a canvas has
//! eight times the resolution of the cells it covers. Dots accumulate
//! directly into the buffer — the existing braille glyph in a cell is
//! decoded, the new dot is OR'd in, and the result written back — so
//! plotting needs no scratch allocation.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Base of the braille block; the low 8 bits select which dots are lit.
const braille_base: u21 = 0x2800;

/// Bit index for a dot at (dx, dy) within a cell, following the braille
/// dot numbering (the fourth row is the two high bits).
fn dotBit(dx: u1, dy: u2) u3 {
    return switch (dy) {
        0 => if (dx == 0) 0 else 3,
        1 => if (dx == 0) 1 else 4,
        2 => if (dx == 0) 2 else 5,
        3 => if (dx == 0) 6 else 7,
    };
}

/// A drawing surface over a rectangle of the buffer.
///
/// Unlike the other widgets this is not a `render(area, buf)` type: you
/// construct it around a buffer and call drawing methods, because the
/// shapes come from your own data.
pub const Canvas = struct {
    buf: *Buffer,
    area: Rect,
    /// Logical coordinate range mapped across the area's width.
    x_bounds: [2]f64 = .{ 0, 1 },
    /// Logical range mapped across the height, increasing upwards.
    y_bounds: [2]f64 = .{ 0, 1 },
    style: Style = .{},

    pub fn init(buf: *Buffer, area: Rect) Canvas {
        return .{ .buf = buf, .area = area };
    }

    pub fn dotWidth(self: Canvas) u32 {
        return @as(u32, self.area.width) * 2;
    }

    pub fn dotHeight(self: Canvas) u32 {
        return @as(u32, self.area.height) * 4;
    }

    /// Plots a single point in logical coordinates.
    pub fn point(self: *Canvas, x: f64, y: f64) void {
        const p = self.project(x, y) orelse return;
        self.setDot(p[0], p[1]);
    }

    /// Draws a straight line between two logical points.
    pub fn line(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void {
        const a = self.project(x0, y0) orelse return;
        const b = self.project(x1, y1) orelse return;
        self.dotLine(a[0], a[1], b[0], b[1]);
    }

    /// Maps logical coordinates to dot coordinates, or null if the point
    /// is outside the canvas or the bounds are degenerate.
    fn project(self: Canvas, x: f64, y: f64) ?[2]u32 {
        if (self.area.isEmpty()) return null;
        const xs = self.x_bounds[1] - self.x_bounds[0];
        const ys = self.y_bounds[1] - self.y_bounds[0];
        if (xs == 0 or ys == 0) return null;
        if (!std.math.isFinite(x) or !std.math.isFinite(y)) return null;

        const fx = (x - self.x_bounds[0]) / xs;
        // Larger y values sit higher on screen, so the axis is flipped.
        const fy = 1.0 - (y - self.y_bounds[0]) / ys;
        if (fx < 0 or fx > 1 or fy < 0 or fy > 1) return null;

        const max_x: f64 = @floatFromInt(self.dotWidth() - 1);
        const max_y: f64 = @floatFromInt(self.dotHeight() - 1);
        return .{
            @intFromFloat(@round(fx * max_x)),
            @intFromFloat(@round(fy * max_y)),
        };
    }

    /// Lights one dot, merging with whatever is already in that cell.
    fn setDot(self: *Canvas, dx: u32, dy: u32) void {
        if (dx >= self.dotWidth() or dy >= self.dotHeight()) return;
        const cx: u16 = self.area.x + @as(u16, @intCast(dx / 2));
        const cy: u16 = self.area.y + @as(u16, @intCast(dy / 4));
        if (!self.buf.area.contains(.{ .x = cx, .y = cy })) return;

        const bit = dotBit(@intCast(dx % 2), @intCast(dy % 4));
        const existing = self.buf.getCell(cx, cy);
        var bits: u8 = 0;
        // Merge with an existing braille glyph; anything else is replaced.
        if (std.unicode.utf8Decode(existing.bytes())) |cp| {
            if (cp >= braille_base and cp <= braille_base + 0xff)
                bits = @intCast(cp - braille_base);
        } else |_| {}

        bits |= @as(u8, 1) << bit;
        var encoded: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(braille_base + @as(u21, bits), &encoded) catch return;
        _ = self.buf.setCell(cx, cy, encoded[0..n], self.style);
    }

    /// Bresenham's line algorithm in dot space.
    fn dotLine(self: *Canvas, x0: u32, y0: u32, x1: u32, y1: u32) void {
        var x: i64 = x0;
        var y: i64 = y0;
        const tx: i64 = x1;
        const ty: i64 = y1;
        const dx: i64 = @intCast(@abs(tx - x));
        const dy: i64 = -@as(i64, @intCast(@abs(ty - y)));
        const sx: i64 = if (x < tx) 1 else -1;
        const sy: i64 = if (y < ty) 1 else -1;
        var err = dx + dy;

        while (true) {
            self.setDot(@intCast(x), @intCast(y));
            if (x == tx and y == ty) break;
            const e2 = 2 * err;
            if (e2 >= dy) {
                err += dy;
                x += sx;
            }
            if (e2 <= dx) {
                err += dx;
                y += sy;
            }
        }
    }
};

/// A braille line plot of a single series, sampled evenly across the
/// width. Wrap it in a `Block` if you want a frame or a title.
pub const Chart = struct {
    series: []const f64,
    /// Vertical range. Defaults to the series' own min and max, padded
    /// so a flat series still renders.
    y_bounds: ?[2]f64 = null,
    style: Style = .{},
    mode: enum { line, points } = .line,

    pub fn render(self: Chart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.series.len == 0) return;

        var canvas = Canvas.init(buf, area);
        canvas.style = self.style;
        canvas.x_bounds = .{ 0, @floatFromInt(@max(self.series.len - 1, 1)) };
        canvas.y_bounds = self.y_bounds orelse self.autoBounds();

        if (self.series.len == 1 or self.mode == .points) {
            for (self.series, 0..) |v, i| canvas.point(@floatFromInt(i), v);
            return;
        }
        for (self.series[1..], 0..) |v, i| {
            canvas.line(@floatFromInt(i), self.series[i], @floatFromInt(i + 1), v);
        }
    }

    fn autoBounds(self: Chart) [2]f64 {
        var lo = self.series[0];
        var hi = self.series[0];
        for (self.series) |v| {
            if (!std.math.isFinite(v)) continue;
            lo = @min(lo, v);
            hi = @max(hi, v);
        }
        // A flat series would give a zero-height range, which projects
        // to nothing; give it a nominal band instead.
        if (hi - lo < 1e-9) return .{ lo - 0.5, hi + 0.5 };
        return .{ lo, hi };
    }
};

const testing = std.testing;

fn isBraille(cell_bytes: []const u8) bool {
    const cp = std.unicode.utf8Decode(cell_bytes) catch return false;
    return cp >= braille_base and cp <= braille_base + 0xff;
}

test "a point lights exactly one dot" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 1));
    defer buf.deinit();

    var canvas = Canvas.init(&buf, buf.area);
    // Bottom-left of the cell in logical space.
    canvas.point(0, 0);

    // Dot 7 of the first column is the bottom-left, i.e. bit 6.
    const cp = try std.unicode.utf8Decode(buf.getCell(0, 0).bytes());
    try testing.expectEqual(braille_base + 0x40, cp);
}

test "dots accumulate within one cell" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 1));
    defer buf.deinit();

    var canvas = Canvas.init(&buf, buf.area);
    canvas.point(0, 0); // bottom-left, bit 6
    canvas.point(1, 1); // top-right, bit 3

    const cp = try std.unicode.utf8Decode(buf.getCell(0, 0).bytes());
    try testing.expectEqual(braille_base + 0x48, cp);
}

test "points outside the bounds are dropped" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 2, 2));
    defer buf.deinit();

    var canvas = Canvas.init(&buf, buf.area);
    canvas.point(5, 5);
    canvas.point(-1, 0);
    canvas.point(std.math.nan(f64), 0);
    try testing.expect(!isBraille(buf.getCell(0, 0).bytes()));
}

test "a line spans the canvas" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    var canvas = Canvas.init(&buf, buf.area);
    canvas.line(0, 0, 1, 0);

    // Every cell along the bottom edge gets at least one dot.
    var x: u16 = 0;
    while (x < 4) : (x += 1)
        try testing.expect(isBraille(buf.getCell(x, 0).bytes()));
}

test "chart plots a rising series across the width" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 2));
    defer buf.deinit();

    (Chart{ .series = &.{ 0, 1, 2, 3 } }).render(buf.area, &buf);

    // A rising line ends high on the right and low on the left.
    try testing.expect(isBraille(buf.getCell(0, 1).bytes()));
    try testing.expect(isBraille(buf.getCell(3, 0).bytes()));
    try testing.expect(!isBraille(buf.getCell(0, 0).bytes()));
}

test "a flat series still renders" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 2));
    defer buf.deinit();

    (Chart{ .series = &.{ 5, 5, 5, 5 } }).render(buf.area, &buf);
    try testing.expect(isBraille(buf.getCell(0, 1).bytes()));
}

test "a single-sample series does not crash" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 3, 1));
    defer buf.deinit();
    (Chart{ .series = &.{1} }).render(buf.area, &buf);
}

test "explicit y bounds clip the series" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 2, 1));
    defer buf.deinit();

    // Everything sits above the band, so nothing is plotted.
    (Chart{ .series = &.{ 10, 20 }, .y_bounds = .{ 0, 1 } }).render(buf.area, &buf);
    try testing.expect(!isBraille(buf.getCell(0, 0).bytes()));
}
