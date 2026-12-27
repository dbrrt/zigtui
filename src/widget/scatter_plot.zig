//! `ScatterPlot`: points in groups, each with a mark of its own.

const canvas = @import("canvas.zig");
const Axis = canvas.Axis;
const Chart = canvas.Chart;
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

pub const ScatterGroup = struct {
    name: []const u8 = "",
    points: []const [2]f64,
    /// Drawn at each point. Empty for a braille dot, which is finer but looks
    /// the same in every group.
    symbol: []const u8 = "●",
    style: Style = .{},
};

pub const ScatterPlot = struct {
    groups: []const ScatterGroup,
    /// Ranges, if they should not be those of the points.
    x_bounds: ?[2]f64 = null,
    y_bounds: ?[2]f64 = null,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    legend: bool = false,

    fn range(self: ScatterPlot, axis: usize) [2]f64 {
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        for (self.groups) |group| for (group.points) |p| {
            if (!std.math.isFinite(p[axis])) continue;
            lo = @min(lo, p[axis]);
            hi = @max(hi, p[axis]);
        };
        return canvas.usableRange(lo, hi);
    }

    fn inside(v: f64, bounds: [2]f64) bool {
        return v >= @min(bounds[0], bounds[1]) and v <= @max(bounds[0], bounds[1]);
    }

    pub fn render(self: ScatterPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const xs = self.x_bounds orelse (if (self.x_axis) |axis| axis.bounds else null) orelse self.range(0);
        const ys = self.y_bounds orelse (if (self.y_axis) |axis| axis.bounds else null) orelse self.range(1);
        const frame: Chart = .{ .x_axis = self.x_axis, .y_axis = self.y_axis, .axis_style = self.axis_style };
        const plot = frame.renderAxes(area, xs, ys, buf);

        var named: [8]ScatterGroup = undefined;
        for (self.groups, 0..) |group, g| {
            const st = canvas.seriesStyle(group.style, g);
            if (g < named.len) {
                named[g] = group;
                named[g].style = st;
                if (group.symbol.len == 0) named[g].symbol = "⠂";
            }
            var dots = canvas.Canvas.init(buf, plot);
            dots.x_bounds = xs;
            dots.y_bounds = ys;
            dots.style = st;
            for (group.points) |p| {
                if (!inside(p[0], xs) or !inside(p[1], ys)) continue;
                if (group.symbol.len == 0) {
                    dots.point(p[0], p[1]);
                    continue;
                }
                const x: u16 = @intFromFloat(@round(canvas.position(p[0], xs) * @as(f64, @floatFromInt(plot.width - 1))));
                const y: u16 = @intFromFloat(@round(canvas.position(p[1], ys) * @as(f64, @floatFromInt(plot.height - 1))));
                _ = buf.setString(plot.x + x, plot.bottom() - 1 - y, group.symbol, plot.width - x, st);
            }
        }
        if (self.legend) canvas.drawLegend(named[0..@min(self.groups.len, named.len)], plot, self.axis_style, buf);
    }
};

test "groups of points" {
    const testing = std.testing;
    var plot: ScatterPlot = .{
        .groups = &.{
            .{ .name = "a", .points = &.{ .{ 0, 0 }, .{ 4, 2 }, .{ std.math.nan(f64), 1 } } },
            .{ .name = "b", .points = &.{.{ 2, 1 }}, .symbol = "x" },
        },
        .legend = true,
    };
    try @import("../testing.zig").expectRender(testing.allocator, 9, 3, plot, "      ● a\n    x x b\n●");
    plot.x_bounds = .{ 0, 2 };
    plot.legend = false;
    try @import("../testing.zig").expectRender(testing.allocator, 9, 3, plot, "\n        x\n●");
    plot.groups = &.{};
    plot.x_axis = .{};
    for (0..9) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        plot.render(buf.area, &buf);
    };
}
