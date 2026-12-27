//! `Histogram`: how many values fall into each part of a range.

const bars = @import("../bars.zig");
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

pub const Histogram = struct {
    /// Values counted in each bin, all of the same width.
    bins: []const u64,
    /// Range that the bins divide up, for the x axis.
    bounds: [2]f64 = .{ 0, 1 },
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    filled_style: Style = Style.default.withFg(.blue),

    /// Counts values into `out`, one entry per bin. The bins go from the
    /// smallest value to the largest unless there are `bounds`. Values
    /// outside of those are left out.
    pub fn count(values: []const f64, bounds: ?[2]f64, out: []u64) Histogram {
        @memset(out, 0);
        const range = bounds orelse blk: {
            var lo = std.math.inf(f64);
            var hi = -std.math.inf(f64);
            for (values) |v| if (std.math.isFinite(v)) {
                lo = @min(lo, v);
                hi = @max(hi, v);
            };
            break :blk canvas.usableRange(lo, hi);
        };
        if (out.len > 0) for (values) |v| {
            if (!(v >= range[0] and v <= range[1])) continue;
            const place = canvas.position(v, range) * @as(f64, @floatFromInt(out.len));
            // The largest value belongs to the last bin.
            out[@min(@as(usize, @intFromFloat(place)), out.len - 1)] += 1;
        };
        return .{ .bins = out, .bounds = range };
    }

    pub fn render(self: Histogram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.bins.len == 0) return;
        const highest = @max(std.mem.max(u64, self.bins), 1);
        const frame: Chart = .{ .x_axis = self.x_axis, .y_axis = self.y_axis, .axis_style = self.axis_style };
        const plot = frame.renderAxes(area, self.bounds, .{ 0, @floatFromInt(highest) }, buf);
        for (0..plot.width) |c| {
            // With more bins than columns, the highest of them shows.
            const from = c * self.bins.len / plot.width;
            const to = @max((c + 1) * self.bins.len / plot.width, from + 1);
            const value = std.mem.max(u64, self.bins[from..to]);
            const lane: Rect = .init(plot.x + @as(u16, @intCast(c)), plot.y, 1, plot.height);
            // Even a single value leaves a trace.
            const level = @max(bars.scale(value, highest, @as(u32, plot.height) * 8), @intFromBool(value > 0));
            bars.draw(buf, lane, .up, 0, level, self.filled_style);
        }
    }
};

test "values are counted and drawn" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var bins: [4]u64 = undefined;
    const histogram: Histogram = .count(&.{ 0, 1, 1.5, 3, 4, 4, 4, std.math.nan(f64) }, null, &bins);
    try testing.expectEqualSlices(u64, &.{ 1, 2, 0, 4 }, &bins);
    try testing.expectEqual([2]f64{ 0, 4 }, histogram.bounds);
    try expectRender(testing.allocator, 8, 2, histogram, "      ██\n▄▄██  ██");
    try expectRender(testing.allocator, 2, 1, histogram, "▄█");
    _ = Histogram.count(&.{ 1, 5, 9 }, .{ 0, 5 }, &bins);
    try testing.expectEqualSlices(u64, &.{ 1, 0, 0, 1 }, &bins);
    try expectRender(testing.allocator, 4, 1, Histogram.count(&.{}, null, &bins), "");
}
