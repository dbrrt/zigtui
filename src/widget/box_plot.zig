//! `BoxPlot`: the median, the middle half and the outliers of each group.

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

pub const BoxGroup = struct {
    name: []const u8 = "",
    /// Ends of the whiskers.
    low: f64,
    high: f64,
    /// Ends of the box, with half of the values between them.
    q1: f64,
    q3: f64,
    median: f64,
    /// Values drawn as points. Those between the whiskers are left out, so
    /// this can be all of them.
    values: []const f64 = &.{},
    style: Style = .{},

    /// Works out a group. It sorts `values` in place, and the group keeps
    /// pointing at them. A whisker ends at the last value within one and a
    /// half times the width of the box.
    pub fn of(name: []const u8, values: []f64) BoxGroup {
        std.mem.sort(f64, values, {}, std.sort.asc(f64));
        const q1 = quantile(values, 0.25);
        const q3 = quantile(values, 0.75);
        const reach = (q3 - q1) * 1.5;
        var out: BoxGroup = .{ .name = name, .low = q1, .high = q3, .q1 = q1, .q3 = q3, .median = quantile(values, 0.5), .values = values };
        for (values) |v| {
            if (v >= q1 - reach) out.low = @min(out.low, v);
            if (v <= q3 + reach) out.high = @max(out.high, v);
        }
        return out;
    }

    /// Between the two nearest values if need be.
    fn quantile(sorted: []const f64, q: f64) f64 {
        if (sorted.len == 0) return 0;
        const place = q * @as(f64, @floatFromInt(sorted.len - 1));
        const i: usize = @intFromFloat(@floor(place));
        const next = sorted[@min(i + 1, sorted.len - 1)];
        return sorted[i] + (next - sorted[i]) * (place - @floor(place));
    }
};

pub const BoxPlot = struct {
    groups: []const BoxGroup,
    /// Defaults to everything there is to show.
    bounds: ?[2]f64 = null,
    axis: ?Axis = .{},
    symbol: []const u8 = "•",
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},

    fn range(self: BoxPlot) [2]f64 {
        if (self.bounds) |bounds| return bounds;
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        for (self.groups) |group| {
            lo = @min(lo, group.low);
            hi = @max(hi, group.high);
            for (group.values) |v| {
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        return canvas.usableRange(lo, hi);
    }

    /// Boxes of 3 rows, or bars of one row when those do not fit.
    pub fn render(self: BoxPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.groups.len == 0) return;
        var gutter: u16 = 0;
        for (self.groups) |group| gutter = @max(gutter, text.width(group.name) +| 1);
        if (gutter >= area.width / 2) gutter = 0;
        const bounds = self.range();
        const frame: Chart = .{ .x_axis = self.axis, .axis_style = self.axis_style };
        const plot = frame.renderAxes(.init(area.x + gutter, area.y, area.width - gutter, area.height), bounds, .{ 0, 1 }, buf);
        const rows: u16 = if (self.groups.len * 3 <= plot.height) 3 else 1;
        for (self.groups, 0..) |group, i| {
            if ((i + 1) * rows > plot.height) return;
            const lane: Rect = .init(plot.x, plot.y + @as(u16, @intCast(i)) * rows, plot.width, rows);
            const middle = lane.y + rows / 2;
            if (gutter > 0) _ = buf.setString(area.x, middle, group.name, gutter - 1, self.label_style);
            self.renderGroup(group, lane, middle, bounds, canvas.seriesStyle(group.style, i), buf);
        }
    }

    fn renderGroup(self: BoxPlot, group: BoxGroup, lane: Rect, y: u16, bounds: [2]f64, st: Style, buf: *Buffer) void {
        const low = column(group.low, lane, bounds);
        const high = column(group.high, lane, bounds);
        const left = column(group.q1, lane, bounds);
        const right = column(group.q3, lane, bounds);
        const median = column(group.median, lane, bounds);
        for (group.values) |v| {
            if (v >= group.low and v <= group.high) continue;
            if (v < bounds[0] or v > bounds[1]) continue;
            _ = buf.setCell(column(v, lane, bounds), y, self.symbol, st);
        }
        if (high >= low) buf.fill(.init(low, y, high - low + 1, 1), "─", st);
        if (low < left) _ = buf.setCell(low, y, "├", st);
        if (high > right) _ = buf.setCell(high, y, "┤", st);
        if (right < left) return;
        if (lane.height < 3) {
            buf.fill(.init(left, y, right - left + 1, 1), "█", st);
            _ = buf.setCell(median, y, "│", st.withReverse());
            return;
        }
        for ([_]u16{ lane.y, y, y + 1 }, [_][4][]const u8{ .{ "┌", "─", "┐", "┬" }, .{ "┤", " ", "├", "│" }, .{ "└", "─", "┘", "┴" } }) |row, part| {
            buf.fill(.init(left, row, right - left + 1, 1), part[1], st);
            const side_row = row == y;
            _ = buf.setCell(left, row, if (side_row and low == left) "│" else part[0], st);
            _ = buf.setCell(right, row, if (side_row and high == right) "│" else part[2], st);
            _ = buf.setCell(median, row, if (median == left or median == right) (if (side_row) "┃" else part[1]) else part[3], st);
        }
    }

    fn column(value: f64, lane: Rect, bounds: [2]f64) u16 {
        return lane.x + @as(u16, @intFromFloat(@round(canvas.position(value, bounds) * @as(f64, @floatFromInt(lane.width - 1)))));
    }
};

test "quartiles, whiskers and outliers" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var values = [_]f64{ 7, 3, 4, 5, 6, 8, 20 };
    const group: BoxGroup = .of("tea", &values);
    try testing.expectEqual(4.5, group.q1);
    try testing.expectEqual(6, group.median);
    try testing.expectEqual(7.5, group.q3);
    try testing.expectEqual(3, group.low);
    try testing.expectEqual(8, group.high);
    var plot: BoxPlot = .{ .groups = &.{group}, .bounds = .{ 0, 20 }, .axis = null };
    try expectRender(testing.allocator, 25, 3, plot,
        \\         ┌┬─┐
        \\tea    ├─┤│ │           •
        \\         └┴─┘
    );
    try expectRender(testing.allocator, 25, 1, plot, "tea    ├─█│██           •");
    plot.groups = &.{ .of("", &.{}), .of("x", values[0..1]) };
    plot.bounds = null;
    plot.axis = .{};
    for (0..12) |w| for (0..9) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        plot.render(buf.area, &buf);
    };
}
