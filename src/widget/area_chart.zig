//! `AreaChart`: series filled down to zero, one before the other or stacked.

const bars = @import("../bars.zig");
const canvas = @import("canvas.zig");
const Axis = canvas.Axis;
const Chart = canvas.Chart;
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

pub const AreaChart = struct {
    /// The `values` of each one are drawn, from back to front or from the
    /// bottom up. Negative values count as 0.
    datasets: []const Dataset,
    stacked: bool = false,
    /// Defaults to 0 and the highest point.
    y_bounds: ?[2]f64 = null,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    legend: bool = false,

    /// The value at a place from 0 to 1 along the x axis, between two samples
    /// if need be.
    fn sample(data: Dataset, at: f64) f64 {
        if (data.values.len == 0) return 0;
        const place = at * @as(f64, @floatFromInt(data.values.len - 1));
        const i: usize = @intFromFloat(@floor(place));
        const a = data.values[i];
        const b = data.values[@min(i + 1, data.values.len - 1)];
        const v = a + (b - a) * (place - @floor(place));
        return if (std.math.isFinite(v)) @max(v, 0) else 0;
    }

    fn highest(self: AreaChart) f64 {
        var hi: f64 = 0;
        if (!self.stacked) {
            for (self.datasets) |data| for (data.values) |v| {
                if (std.math.isFinite(v)) hi = @max(hi, v);
            };
            return hi;
        }
        // Between samples the sum is on a straight line, so it is highest at
        // one of them.
        for (self.datasets) |by| {
            for (0..by.values.len) |i| {
                const at = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(@max(by.values.len - 1, 1)));
                var sum: f64 = 0;
                for (self.datasets) |data| sum += sample(data, at);
                hi = @max(hi, sum);
            }
        }
        return hi;
    }

    pub fn render(self: AreaChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var longest: usize = 1;
        for (self.datasets) |data| longest = @max(longest, data.values.len);
        const hi = self.highest();
        const bounds = self.y_bounds orelse [2]f64{ 0, if (hi > 0) hi else 1 };
        const frame: Chart = .{ .x_axis = self.x_axis, .y_axis = self.y_axis, .axis_style = self.axis_style };
        const x_bounds = (if (self.x_axis) |axis| axis.bounds else null) orelse [2]f64{ 0, @floatFromInt(@max(longest - 1, 1)) };
        const plot = frame.renderAxes(area, x_bounds, bounds, buf);

        for (0..plot.width) |c| {
            const at = @as(f64, @floatFromInt(c)) / @as(f64, @floatFromInt(@max(plot.width - 1, 1)));
            const lane: Rect = .init(plot.x + @as(u16, @intCast(c)), plot.y, 1, plot.height);
            if (!self.stacked) {
                for (self.datasets, 0..) |data, i| fill(lane, sample(data, at), bounds, canvas.seriesStyle(data.style, i), buf);
                continue;
            }
            var sum: f64 = 0;
            for (self.datasets) |data| sum += sample(data, at);
            var i = self.datasets.len;
            while (i > 0) {
                i -= 1;
                fill(lane, sum, bounds, canvas.seriesStyle(self.datasets[i].style, i), buf);
                sum -= sample(self.datasets[i], at);
            }
        }
        if (self.legend) {
            var x: [8]Dataset = undefined;
            const n = @min(self.datasets.len, x.len);
            for (self.datasets[0..n], x[0..n], 0..) |data, *slot, i| {
                slot.* = data;
                slot.style = canvas.seriesStyle(data.style, i);
            }
            canvas.drawLegend(x[0..n], plot, self.axis_style, buf);
        }
    }

    fn fill(lane: Rect, value: f64, bounds: [2]f64, style: Style, buf: *Buffer) void {
        const to: u32 = @intFromFloat(@round(canvas.position(value, bounds) * @as(f64, @floatFromInt(@as(u32, lane.height) * 8))));
        bars.draw(buf, lane, .up, 0, to / 8 * 8, style);
        if (to % 8 == 0) return;
        // What is behind shows through the rest of the last cell. A cell has
        // room for two colors, so when the area behind ends in it too, the
        // higher one of them is drawn.
        var st = style;
        const behind = buf.getCell(lane.x, lane.bottom() - 1 - @as(u16, @intCast(to / 8)));
        const symbol = std.unicode.utf8Decode(behind.bytes()) catch ' ';
        if (symbol == '█') {
            st.bg = behind.style.fg;
        } else if (symbol >= '▁' and symbol < '█' and symbol - '▁' + 1 > to % 8) return;
        bars.draw(buf, lane, .up, to / 8 * 8, to, st);
    }
};

test "areas, side by side and stacked" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var chart: AreaChart = .{ .datasets = &.{ .{ .values = &.{ 0, 4 } }, .{ .values = &.{ 2, 0 }, .style = Style.default.withFg(.red) } } };
    try expectRender(testing.allocator, 5, 2, chart, "   ▄█\n█▆▄▂█");
    chart.stacked = true;
    try expectRender(testing.allocator, 5, 2, chart, " ▂▄▆█\n█▄███");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 5, 2));
    defer buf.deinit();
    chart.render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 1).style.fg.eql(.red));
    try testing.expect(buf.getCell(4, 1).style.fg.eql(.blue));
    chart.datasets = &.{.{ .values = &.{ std.math.nan(f64), -3 } }};
    chart.x_axis = .{};
    chart.y_axis = .{};
    for (0..12) |w| for (0..7) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        chart.render(small.area, &small);
    };
}
