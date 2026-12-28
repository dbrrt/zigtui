//! `Canvas` and `Chart`: sub-cell plotting with braille characters.
//!
//! Each terminal cell holds a 2×4 grid of braille dots, so a canvas has
//! eight times the resolution of the cells it covers. Dots accumulate
//! directly into the buffer — the existing braille glyph in a cell is
//! decoded, the new dot is OR'd in, and the result written back — so
//! plotting needs no scratch allocation.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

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
        const ends = self.clip(.{ x0, y0 }, .{ x1, y1 }) orelse return;
        const a = self.project(ends[0][0], ends[0][1]) orelse return;
        const b = self.project(ends[1][0], ends[1][1]) orelse return;
        self.dotLine(a[0], a[1], b[0], b[1]);
    }

    /// The part of a line inside the bounds, by Liang and Barsky.
    fn clip(self: Canvas, a: [2]f64, b: [2]f64) ?[2][2]f64 {
        var from: f64 = 0;
        var to: f64 = 1;
        for ([_][2]f64{ self.x_bounds, self.y_bounds }, 0..) |bounds, axis| {
            const lo = @min(bounds[0], bounds[1]);
            const hi = @max(bounds[0], bounds[1]);
            const d = b[axis] - a[axis];
            if (!std.math.isFinite(d) or !std.math.isFinite(hi - lo)) return null;
            if (d == 0) {
                if (a[axis] < lo or a[axis] > hi) return null;
                continue;
            }
            const t0 = (lo - a[axis]) / d;
            const t1 = (hi - a[axis]) / d;
            from = @max(from, @min(t0, t1));
            to = @min(to, @max(t0, t1));
        }
        if (from > to) return null;
        var ends: [2][2]f64 = undefined;
        for ([_]f64{ from, to }, &ends) |t, *end| {
            for (0..2) |axis| {
                const bounds = if (axis == 0) self.x_bounds else self.y_bounds;
                // Rounding must not push an end back outside.
                end[axis] = std.math.clamp(a[axis] + t * (b[axis] - a[axis]), @min(bounds[0], bounds[1]), @max(bounds[0], bounds[1]));
            }
        }
        return ends;
    }

    /// Outlines the rectangle with these opposite corners.
    pub fn rect(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void {
        self.line(x0, y0, x1, y0);
        self.line(x0, y1, x1, y1);
        self.line(x0, y0, x0, y1);
        self.line(x1, y0, x1, y1);
    }

    pub fn circle(self: *Canvas, x: f64, y: f64, radius: f64) void {
        // One step per dot of the outline, and a few more to leave no gaps.
        const span = @max(@abs(radius / (self.x_bounds[1] - self.x_bounds[0])) * @as(f64, @floatFromInt(self.dotWidth())), @abs(radius / (self.y_bounds[1] - self.y_bounds[0])) * @as(f64, @floatFromInt(self.dotHeight())));
        if (!std.math.isFinite(span)) return;
        const steps: usize = @intFromFloat(std.math.clamp(span * 8, 8, 20_000));
        for (0..steps) |i| {
            const angle = std.math.tau * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps));
            self.point(x + radius * @cos(angle), y + radius * @sin(angle));
        }
    }

    pub fn fillRect(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void {
        const Shape = struct {
            lo: [2]f64,
            hi: [2]f64,
            fn contains(shape: @This(), x: f64, y: f64) bool {
                return x >= shape.lo[0] and x <= shape.hi[0] and y >= shape.lo[1] and y <= shape.hi[1];
            }
        };
        self.fill(Shape{ .lo = .{ @min(x0, x1), @min(y0, y1) }, .hi = .{ @max(x0, x1), @max(y0, y1) } });
    }

    pub fn fillCircle(self: *Canvas, x: f64, y: f64, radius: f64) void {
        const Shape = struct {
            x: f64,
            y: f64,
            radius: f64,
            fn contains(shape: @This(), px: f64, py: f64) bool {
                return std.math.hypot(px - shape.x, py - shape.y) <= shape.radius;
            }
        };
        self.fill(Shape{ .x = x, .y = y, .radius = @abs(radius) });
    }

    /// Lights every dot for which `shape.contains(x, y)` is true.
    pub fn fill(self: *Canvas, shape: anytype) void {
        for (0..self.dotHeight()) |dy| {
            for (0..self.dotWidth()) |dx| {
                const pos = self.unproject(@intCast(dx), @intCast(dy));
                if (shape.contains(pos[0], pos[1])) self.setDot(@intCast(dx), @intCast(dy));
            }
        }
    }

    /// Writes text starting at a logical point. It replaces the dots there.
    pub fn text(self: *Canvas, x: f64, y: f64, string: []const u8, style: Style) void {
        const p = self.project(x, y) orelse return;
        const cx: u16 = @intCast(p[0] / 2);
        _ = self.buf.setString(self.area.x + cx, self.area.y + @as(u16, @intCast(p[1] / 4)), string, self.area.width - cx, style);
    }

    fn unproject(self: Canvas, dx: u32, dy: u32) [2]f64 {
        const fx = @as(f64, @floatFromInt(dx)) / @as(f64, @floatFromInt(self.dotWidth() - 1));
        const fy = @as(f64, @floatFromInt(dy)) / @as(f64, @floatFromInt(self.dotHeight() - 1));
        return .{
            self.x_bounds[0] + fx * (self.x_bounds[1] - self.x_bounds[0]),
            self.y_bounds[1] - fy * (self.y_bounds[1] - self.y_bounds[0]),
        };
    }

    /// Maps logical coordinates to dot coordinates, or null if the point
    /// is outside the canvas or the bounds are degenerate.
    fn project(self: Canvas, x: f64, y: f64) ?[2]u32 {
        if (self.area.isEmpty()) return null;
        const xs = self.x_bounds[1] - self.x_bounds[0];
        const ys = self.y_bounds[1] - self.y_bounds[0];
        if (xs == 0 or ys == 0 or !std.math.isFinite(xs) or !std.math.isFinite(ys)) return null;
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

/// One series of a `Chart`.
pub const Dataset = struct {
    name: []const u8 = "",
    /// Values an equal distance apart, at x = 0, 1, 2 and so on.
    values: []const f64 = &.{},
    /// Pairs of x and y, used instead of `values`.
    points: []const [2]f64 = &.{},
    style: Style = .{},
    mode: Mode = .line,

    pub const Mode = enum { line, points };

    fn len(self: Dataset) usize {
        return if (self.points.len > 0) self.points.len else self.values.len;
    }

    fn at(self: Dataset, i: usize) [2]f64 {
        return if (self.points.len > 0) self.points[i] else .{ @floatFromInt(i), self.values[i] };
    }
};

pub const Axis = struct {
    title: []const u8 = "",
    /// Defaults to the range of the data.
    bounds: ?[2]f64 = null,
    /// About this many labels, at round values.
    ticks: u16 = 5,
    /// Labels spread evenly along the axis, used instead of numbers.
    labels: []const []const u8 = &.{},
};

/// A braille plot of one or more series, with optional axes and legend.
/// Wrap it in a `Block` if you want a frame or a title.
pub const Chart = struct {
    /// A single series, sampled evenly across the width.
    series: []const f64 = &.{},
    /// Several series, drawn in order. Used instead of `series`.
    datasets: []const Dataset = &.{},
    /// Vertical range. Defaults to the series' own min and max, padded
    /// so a flat series still renders.
    y_bounds: ?[2]f64 = null,
    style: Style = .{},
    mode: Dataset.Mode = .line,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    /// Names of the datasets, over the top right of the plot.
    legend: bool = false,

    pub fn render(self: Chart, area: Rect, buf: *Buffer) void {
        const single = [_]Dataset{.{ .values = self.series, .style = self.style, .mode = self.mode }};
        const datasets = if (self.datasets.len > 0) self.datasets else &single;
        if (area.isEmpty() or !hasData(datasets)) return;

        const x_bounds = (if (self.x_axis) |axis| axis.bounds else null) orelse range(datasets, 0);
        const y_bounds = self.y_bounds orelse (if (self.y_axis) |axis| axis.bounds else null) orelse range(datasets, 1);

        const plot = self.renderAxes(area, x_bounds, y_bounds, buf);

        for (datasets) |data| {
            var canvas = Canvas.init(buf, plot);
            canvas.style = data.style;
            canvas.x_bounds = x_bounds;
            canvas.y_bounds = y_bounds;
            for (0..data.len()) |i| {
                const here = data.at(i);
                if (data.mode == .points or data.len() == 1) {
                    canvas.point(here[0], here[1]);
                } else if (i > 0) {
                    const last = data.at(i - 1);
                    canvas.line(last[0], last[1], here[0], here[1]);
                }
            }
        }
        if (self.legend) drawLegend(datasets, plot, self.axis_style, buf);
    }

    /// Draws only the axes, for a plot of your own, and returns the area
    /// inside of them.
    pub fn renderAxes(self: Chart, area: Rect, x_bounds: [2]f64, y_bounds: [2]f64, buf: *Buffer) Rect {
        if (area.isEmpty()) return .{};
        const gutter = self.gutterWidth(area, y_bounds);
        const below: u16 = if (self.x_axis != null and area.height > 3) 2 else 0;
        const top: u16 = if (self.y_axis != null and self.y_axis.?.title.len > 0 and area.height > below + 2) 1 else 0;
        const plot: Rect = .init(area.x + gutter, area.y + top, area.width - gutter, area.height - below - top);
        if (gutter > 0) self.renderYAxis(plot, y_bounds, area, buf);
        if (below > 0) self.renderXAxis(plot, x_bounds, area, buf);
        return plot;
    }

    fn hasData(datasets: []const Dataset) bool {
        for (datasets) |data| if (data.len() > 0) return true;
        return false;
    }

    /// Smallest and largest x (0) or y (1).
    fn range(datasets: []const Dataset, axis: usize) [2]f64 {
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        for (datasets) |data| {
            for (0..data.len()) |i| {
                const v = data.at(i)[axis];
                if (!std.math.isFinite(v)) continue;
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        return usableRange(lo, hi);
    }

    /// Steps through the round values between two bounds.
    const Ticks = struct {
        step: f64,
        next_index: f64,
        hi: f64,

        fn init(bounds: [2]f64, count: u16) Ticks {
            const lo = @min(bounds[0], bounds[1]);
            const hi = @max(bounds[0], bounds[1]);
            const step = format.niceStep(hi - lo, count);
            const first = if (std.math.isFinite(hi - lo)) @ceil(lo / step - 1e-9) else std.math.inf(f64);
            return .{ .step = step, .next_index = first, .hi = hi };
        }

        fn next(self: *Ticks) ?f64 {
            // So far from zero that one more step makes no difference.
            if (self.next_index + 1 == self.next_index) return null;
            const value = self.next_index * self.step;
            if (!std.math.isFinite(value) or value > self.hi + self.step * 1e-9) return null;
            self.next_index += 1;
            return value;
        }
    };

    /// Columns for the labels and the line, or 0 when there is no room.
    fn gutterWidth(self: Chart, area: Rect, bounds: [2]f64) u16 {
        const axis = self.y_axis orelse return 0;
        var widest: u16 = 0;
        for (axis.labels) |label| widest = @max(widest, text_mod.width(label));
        if (axis.labels.len == 0) {
            // No more than there are rows for.
            var ticks: Ticks = .init(bounds, @min(axis.ticks, area.height));
            var scratch: [32]u8 = undefined;
            while (ticks.next()) |v| widest = @max(widest, text_mod.width(format.tick(v, ticks.step, &scratch)));
        }
        return if (widest + 1 < area.width / 2) widest + 1 else 0;
    }

    fn renderYAxis(self: Chart, plot: Rect, bounds: [2]f64, area: Rect, buf: *Buffer) void {
        const axis = self.y_axis.?;
        const x = plot.x - 1;
        buf.fill(.init(x, plot.y, 1, plot.height), "│", self.axis_style);
        if (plot.y > area.y) _ = buf.setString(area.x, area.y, axis.title, area.width, self.axis_style);
        const last: f64 = @floatFromInt(plot.height - 1);
        var ticks: Ticks = .init(bounds, @min(axis.ticks, @max(plot.height / 2, 1)));
        var scratch: [32]u8 = undefined;
        var i: usize = 0;
        while (true) : (i += 1) {
            const label, const at = if (axis.labels.len > 0) blk: {
                if (i >= axis.labels.len) break;
                break :blk .{ axis.labels[i], @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(@max(axis.labels.len - 1, 1))) };
            } else blk: {
                const v = ticks.next() orelse break;
                break :blk .{ format.tick(v, ticks.step, &scratch), position(v, bounds) };
            };
            const y = plot.bottom() - 1 - @as(u16, @intFromFloat(@round(at * last)));
            _ = buf.setString(x -| text_mod.width(label), y, label, x - area.x, self.axis_style);
            _ = buf.setCell(x, y, "┤", self.axis_style);
        }
    }

    fn renderXAxis(self: Chart, plot: Rect, bounds: [2]f64, area: Rect, buf: *Buffer) void {
        const axis = self.x_axis.?;
        const y = plot.bottom();
        buf.fill(.init(plot.x, y, plot.width, 1), "─", self.axis_style);
        if (plot.x > area.x) _ = buf.setCell(plot.x - 1, y, "└", self.axis_style);
        const title_w = if (axis.title.len > 0) text_mod.width(axis.title) + 1 else 0;
        const end = if (title_w < plot.width / 2) area.right() - title_w else area.right();
        if (end < area.right()) _ = buf.setString(end + 1, y + 1, axis.title, title_w, self.axis_style);

        const last: f64 = @floatFromInt(plot.width - 1);
        var ticks: Ticks = .init(bounds, @min(axis.ticks, plot.width));
        var scratch: [32]u8 = undefined;
        var free_from = area.x;
        var i: usize = 0;
        while (true) : (i += 1) {
            const label, const at = if (axis.labels.len > 0) blk: {
                if (i >= axis.labels.len) break;
                break :blk .{ axis.labels[i], @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(@max(axis.labels.len - 1, 1))) };
            } else blk: {
                const v = ticks.next() orelse break;
                break :blk .{ format.tick(v, ticks.step, &scratch), position(v, bounds) };
            };
            const x = plot.x + @as(u16, @intFromFloat(@round(at * last)));
            const w = text_mod.width(label);
            if (w > end - area.x) continue;
            const start = std.math.clamp(x -| w / 2, area.x, end - w);
            // A label that would touch the last one is left out.
            if (start < free_from) continue;
            _ = buf.setCell(x, y, "┬", self.axis_style);
            free_from = buf.setString(start, y + 1, label, w, self.axis_style) + 1;
        }
    }
};

/// Colors for the parts of a chart that have none of their own.
pub const series_colors = [_]style_mod.Color{ .blue, .green, .yellow, .magenta, .cyan, .red };

/// The style of a part, with a color by its index if it has none.
pub fn seriesStyle(style: Style, index: usize) Style {
    return if (style.fg.eql(.default)) style.withFg(series_colors[index % series_colors.len]) else style;
}

/// Where `value` is between two bounds, from 0 to 1.
pub fn position(value: f64, bounds: [2]f64) f64 {
    if (std.math.isNan(value) or bounds[0] == bounds[1]) return 0;
    return std.math.clamp((value - bounds[0]) / (bounds[1] - bounds[0]), 0, 1);
}

/// The range from the smallest to the largest value, made wide enough to
/// project onto. Without any value `lo` is above `hi`.
pub fn usableRange(lo: f64, hi: f64) [2]f64 {
    if (lo > hi) return .{ 0, 1 };
    // A flat series would give a zero-height range, which projects
    // to nothing; give it a nominal band instead.
    if (hi - lo <= @abs(hi) * 1e-12) {
        const pad = @max(0.5, @abs(hi) * 1e-3);
        return .{ lo - pad, hi + pad };
    }
    return .{ lo, hi };
}

/// Names at the top right of a plot. The items have a `name`, a `style` and
/// maybe a `symbol`.
pub fn drawLegend(items: anytype, plot: Rect, style: Style, buf: *Buffer) void {
    var widest: u16 = 0;
    for (items) |item| widest = @max(widest, text_mod.width(item.name));
    const w = widest +| 2;
    if (widest == 0 or w > plot.width) return;
    var y = plot.y;
    for (items) |item| {
        if (item.name.len == 0) continue;
        if (y >= plot.bottom()) return;
        const x = plot.right() - w;
        const symbol = if (@hasField(@TypeOf(item), "symbol")) item.symbol else "●";
        _ = buf.setString(x, y, symbol, 1, item.style);
        _ = buf.setString(x + 1, y, " ", 1, .{});
        _ = buf.setString(x + 2, y, item.name, widest, style);
        y += 1;
    }
}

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

const expectRender = @import("../testing.zig").expectRender;

test "a line leaving the canvas is drawn up to the edge" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 4, 1));
    defer buf.deinit();
    var canvas = Canvas.init(&buf, buf.area);
    canvas.line(-1, 0, 2, 0);
    for (0..4) |x| try testing.expectEqualStrings("⣀", buf.getCell(@intCast(x), 0).bytes());
    buf.reset();
    canvas.line(2, 2, 3, 3);
    canvas.line(std.math.nan(f64), 0, 1, 1);
    canvas.line(std.math.inf(f64), 0, 1, 1);
    try testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
}

test "shapes and text on the canvas" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 4, 2));
    defer buf.deinit();
    var canvas = Canvas.init(&buf, buf.area);
    canvas.rect(0, 0, 1, 1);
    try testing.expectEqualStrings("⡏", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("⣸", buf.getCell(3, 1).bytes());
    buf.reset();
    canvas.fillRect(0, 0, 1, 1);
    try testing.expectEqualStrings("⣿", buf.getCell(1, 1).bytes());
    buf.reset();
    canvas.fillCircle(0.5, 0.5, 0.5);
    try testing.expectEqualStrings("⣶", buf.getCell(1, 0).bytes());
    try testing.expect(!std.mem.eql(u8, "⣿", buf.getCell(0, 0).bytes()));
    canvas.text(0, 0, "ab", .{});
    try testing.expectEqualStrings("a", buf.getCell(0, 1).bytes());
    buf.reset();
    canvas.circle(0.5, 0.5, 0.5);
    canvas.circle(0, 0, 1e300);
    canvas.circle(0, 0, std.math.nan(f64));
    try testing.expect(!std.mem.eql(u8, " ", buf.getCell(0, 0).bytes()));
}

test "axes label round values and the legend names the series" {
    const chart: Chart = .{
        .datasets = &.{ .{ .name = "in", .values = &.{ 0, 0, 0 } }, .{ .name = "out", .points = &.{ .{ 0, 0 }, .{ 10, 0 } } } },
        .x_axis = .{ .ticks = 2, .title = "s" },
        .y_axis = .{ .ticks = 2, .bounds = .{ 0, 100 } },
        .legend = true,
    };
    try expectRender(testing.allocator, 20, 6, chart,
        \\100┤           ● in
        \\ 50┤           ● out
        \\   │
        \\  0┤⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀
        \\   └┬───────┬──────┬
        \\    0       5   10 s
    );
}

test "a chart survives any size and odd data" {
    const chart: Chart = .{
        .datasets = &.{ .{ .name = "a", .values = &.{ 1e300, -1e300, std.math.nan(f64) } }, .{} },
        .x_axis = .{ .title = "time" },
        .y_axis = .{ .title = "load", .labels = &.{ "low", "high" } },
        .legend = true,
    };
    for (0..14) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        chart.render(buf.area, &buf);
        (Chart{ .series = &.{7}, .x_axis = .{}, .y_axis = .{} }).render(buf.area, &buf);
    };
}
