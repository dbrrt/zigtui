//! `RadarChart`: several measures of the same things, each on an axis of its
//! own around a center.

const canvas = @import("canvas.zig");
const Dataset = canvas.Dataset;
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

pub const RadarAxis = struct {
    label: []const u8 = "",
    /// The value at the outer end. The center is 0.
    max: f64 = 1,
};

pub const RadarChart = struct {
    /// At least 3.
    axes: []const RadarAxis,
    /// One of the `values` per axis.
    datasets: []const Dataset,
    /// Lines around the center.
    rings: u8 = 2,
    legend: bool = false,
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},

    fn direction(self: RadarChart, i: usize) [2]f64 {
        const angle = std.math.tau * @as(f64, @floatFromInt(i % self.axes.len)) / @as(f64, @floatFromInt(self.axes.len));
        return .{ @sin(angle), @cos(angle) };
    }

    pub fn render(self: RadarChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.axes.len < 3) return;
        var widest: u16 = 0;
        for (self.axes, 0..) |axis, i| {
            if (@abs(self.direction(i)[0]) > 0.1) widest = @max(widest, text.width(axis.label) +| 1);
        }
        const labels = widest *| 2 +| 6 <= area.width and area.height >= 5;
        const plot = if (labels) Rect.init(area.x + widest, area.y + 1, area.width - widest * 2, area.height - 2) else area;

        // Dots are square, so the longer side shows more than the circle.
        const w: f64 = @floatFromInt(@as(u32, plot.width) * 2);
        const h: f64 = @floatFromInt(@as(u32, plot.height) * 4);
        const size = @min(w, h);
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -w / size, w / size };
        dots.y_bounds = .{ -h / size, h / size };
        dots.style = self.axis_style;
        for (0..self.axes.len) |i| {
            const a = self.direction(i);
            const b = self.direction(i + 1);
            dots.line(0, 0, a[0], a[1]);
            for (0..self.rings) |ring| {
                const r = @as(f64, @floatFromInt(ring + 1)) / @as(f64, @floatFromInt(self.rings));
                dots.line(a[0] * r, a[1] * r, b[0] * r, b[1] * r);
            }
        }
        for (self.datasets, 0..) |data, d| {
            dots.style = canvas.seriesStyle(data.style, d);
            for (0..self.axes.len) |i| {
                const a = self.corner(data, i);
                const b = self.corner(data, (i + 1) % self.axes.len);
                dots.line(a[0], a[1], b[0], b[1]);
            }
        }
        if (labels) self.renderLabels(plot, size, area, buf);
        if (self.legend) {
            var named: [8]Dataset = undefined;
            const n = @min(self.datasets.len, named.len);
            for (self.datasets[0..n], named[0..n], 0..) |data, *slot, i| slot.* = .{ .name = data.name, .style = canvas.seriesStyle(data.style, i) };
            canvas.drawLegend(named[0..n], area, self.label_style, buf);
        }
    }

    fn corner(self: RadarChart, data: Dataset, i: usize) [2]f64 {
        const value = if (i < data.values.len) data.values[i] else 0;
        const r = canvas.position(value, .{ 0, self.axes[i].max });
        const d = self.direction(i);
        return .{ d[0] * r, d[1] * r };
    }

    fn renderLabels(self: RadarChart, plot: Rect, size: f64, area: Rect, buf: *Buffer) void {
        const cx = @as(f64, @floatFromInt(plot.x)) + @as(f64, @floatFromInt(plot.width)) / 2;
        const cy = @as(f64, @floatFromInt(plot.y)) + @as(f64, @floatFromInt(plot.height)) / 2;
        for (self.axes, 0..) |axis, i| {
            const d = self.direction(i);
            const w = text.width(axis.label);
            const x = cx + d[0] * (size / 4 + 1);
            const start = if (@abs(d[0]) <= 0.1) x - @as(f64, @floatFromInt(w)) / 2 else if (d[0] > 0) x else x - @as(f64, @floatFromInt(w));
            const y = @floor(cy - d[1] * (size / 8 + 0.5));
            const at_x: u16 = @intFromFloat(std.math.clamp(@round(start), @as(f64, @floatFromInt(area.x)), @as(f64, @floatFromInt(area.right() - 1))));
            const at_y: u16 = @intFromFloat(std.math.clamp(y, @as(f64, @floatFromInt(area.y)), @as(f64, @floatFromInt(area.bottom() - 1))));
            _ = buf.setString(at_x, at_y, axis.label, area.right() - at_x, self.label_style);
        }
    }
};

test "labels sit around the axes" {
    const testing = std.testing;
    var radar: RadarChart = .{
        .axes = &.{ .{ .label = "Taste", .max = 5 }, .{ .label = "Price" }, .{ .label = "Speed" }, .{ .label = "Size" } },
        .datasets = &.{.{ .name = "Ramen", .values = &.{ 5, 0.5, 1 } }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 24, 8));
    defer buf.deinit();
    radar.render(buf.area, &buf);
    const rowText = @import("../testing.zig").rowText;
    const top = try rowText(testing.allocator, &buf, 0);
    defer testing.allocator.free(top);
    const middle = try rowText(testing.allocator, &buf, 4);
    defer testing.allocator.free(middle);
    try testing.expectEqualStrings("Taste", std.mem.trim(u8, top, " "));
    try testing.expect(std.mem.startsWith(u8, std.mem.trimStart(u8, middle, " "), "Size"));
    try testing.expect(std.mem.endsWith(u8, std.mem.trimEnd(u8, middle, " "), "Price"));
    radar.legend = true;
    for (0..20) |w| for (0..7) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        radar.render(small.area, &small);
    };
}
