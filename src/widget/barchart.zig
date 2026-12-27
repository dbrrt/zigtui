//! `BarChart`: labeled bars, horizontal or vertical, with sub-cell
//! precision from the eighth-block characters.

const std = @import("std");
const bars_mod = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Bar = struct {
    label: []const u8 = "",
    value: i64 = 0,
    /// Overrides `BarChart.bar_style` for this bar.
    style: ?Style = null,
    /// Several values in one place, drawn as `BarChart.parts` says. Used
    /// instead of `value`.
    parts: []const BarPart = &.{},

    fn total(self: Bar) i64 {
        if (self.parts.len == 0) return self.value;
        var sum: i64 = 0;
        for (self.parts) |p| sum +|= p.value;
        return sum;
    }
};

pub const BarPart = struct { value: i64, style: Style = .{} };

pub const BarChart = struct {
    bars: []const Bar,
    /// Value mapped to a full-length bar. Defaults to the largest bar.
    max: ?i64 = null,
    /// Value at the other end. Defaults to the smallest bar below zero.
    min: ?i64 = null,
    direction: enum { horizontal, vertical } = .horizontal,
    /// Draw parts next to each other or end to end.
    parts: enum { grouped, stacked } = .grouped,
    /// Thickness of each bar: columns when vertical, rows when horizontal.
    bar_width: u16 = 1,
    /// Blank cells between adjacent bars.
    bar_gap: u16 = 1,
    style: Style = .{},
    bar_style: Style = .{},
    label_style: Style = .{},
    value_style: Style = Style.default.withDim(),
    show_values: bool = true,
    /// Write the ends of the scale next to the bars.
    show_axis: bool = false,

    /// The values from one end of the bars to the other.
    const Scale = struct {
        lo: i64,
        hi: i64,
        /// Length of the lanes in eighths of a cell.
        length: u32,
        /// Where zero is.
        zero: u32,

        fn at(self: Scale, value: i64) u32 {
            if (value >= 0) return self.zero + bars_mod.scale(@intCast(value), @intCast(self.hi), self.length - self.zero);
            return self.zero - bars_mod.scale(@abs(value), @abs(self.lo), self.zero);
        }
    };

    fn scale(self: BarChart, cells: u16) Scale {
        var lo: i64 = 0;
        var hi: i64 = 0;
        for (self.bars) |bar| {
            var up: i64 = 0;
            var down: i64 = 0;
            if (bar.parts.len == 0) {
                up = @max(bar.value, 0);
                down = @min(bar.value, 0);
            }
            for (bar.parts) |p| {
                const stacked = self.parts == .stacked;
                if (p.value >= 0) up = if (stacked) up +| p.value else @max(up, p.value);
                if (p.value < 0) down = if (stacked) down +| p.value else @min(down, p.value);
            }
            hi = @max(hi, up);
            lo = @min(lo, down);
        }
        if (self.max) |max| hi = @max(max, 0);
        if (self.min) |min| lo = @min(min, 0);
        if (hi == 0 and lo == 0) hi = 1;
        // On a whole cell, so that bars on both sides start cleanly.
        const share = @as(f64, @floatFromInt(cells)) * @abs(@as(f64, @floatFromInt(lo))) / (@as(f64, @floatFromInt(hi)) - @as(f64, @floatFromInt(lo)));
        var below: u16 = @intFromFloat(@round(share));
        if (lo < 0 and cells > 1) below = std.math.clamp(below, 1, cells - @intFromBool(hi > 0));
        return .{ .lo = lo, .hi = hi, .length = @as(u32, cells) * 8, .zero = @as(u32, below) * 8 };
    }

    /// Lanes one bar takes across.
    fn thickness(self: BarChart, bar: Bar) u16 {
        const each = @max(self.bar_width, 1);
        if (self.parts == .stacked or bar.parts.len < 2) return each;
        return each *| std.math.lossyCast(u16, bar.parts.len);
    }

    pub fn render(self: BarChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.bars.len == 0) return;
        switch (self.direction) {
            .horizontal => self.renderHorizontal(area, buf),
            .vertical => self.renderVertical(area, buf),
        }
    }

    /// Fills the lanes of one bar. `lanes` is as thick as the bar.
    fn renderBar(self: BarChart, bar: Bar, s: Scale, lanes: Rect, buf: *Buffer) void {
        const vertical = self.direction == .vertical;
        const direction: bars_mod.Direction = if (vertical) .up else .right;
        const each = @max(self.bar_width, 1);
        const single = [_]BarPart{.{ .value = bar.value, .style = bar.style orelse self.bar_style }};
        const parts = if (bar.parts.len > 0) bar.parts else &single;

        var up: i64 = 0;
        var down: i64 = 0;
        for (parts, 0..) |p, n| {
            var from = s.zero;
            var to = s.at(p.value);
            var first: u16 = 0;
            if (self.parts == .stacked and bar.parts.len > 0) {
                const base = if (p.value >= 0) &up else &down;
                from = s.at(base.*);
                base.* +|= p.value;
                to = s.at(base.*);
                // Two colors cannot share a cell, so parts meet at whole ones.
                from = (from + 4) / 8 * 8;
                if (n + 1 < parts.len) to = (to + 4) / 8 * 8;
            } else first = std.math.lossyCast(u16, n) *| each;

            for (0..each) |i| {
                const offset = first +| @as(u16, @intCast(i));
                if (offset >= if (vertical) lanes.width else lanes.height) break;
                const lane: Rect = if (vertical)
                    .init(lanes.x + offset, lanes.y, 1, lanes.height)
                else
                    .init(lanes.x, lanes.y + offset, lanes.width, 1);
                bars_mod.draw(buf, lane, direction, @min(from, to), @max(from, to), p.style);
            }
        }
    }

    fn formatValue(value: i64, out: []u8) []const u8 {
        return std.fmt.bufPrint(out, "{d}", .{value}) catch out[0..0];
    }

    /// Rows of `label ████▌ 42`, one bar per row.
    fn renderHorizontal(self: BarChart, area: Rect, buf: *Buffer) void {
        // Reserve label and value gutters, capped so the bar keeps room.
        var label_w: u16 = 0;
        var value_w: u16 = 0;
        var scratch: [24]u8 = undefined;
        for (self.bars) |b| {
            label_w = @max(label_w, text.width(b.label));
            if (self.show_values)
                value_w = @max(value_w, text.width(formatValue(b.total(), &scratch)));
        }
        label_w = @min(label_w, area.width / 3);
        value_w = @min(value_w, area.width / 4);

        const label_gutter = if (label_w > 0) label_w + 1 else 0;
        const value_gutter = if (value_w > 0) value_w + 1 else 0;
        const axis_rows: u16 = @intFromBool(self.show_axis and area.height > 1);
        const lanes: Rect = .init(area.x + label_gutter, area.y, area.width -| label_gutter -| value_gutter, area.height - axis_rows);
        if (lanes.width == 0) return;
        const s = self.scale(lanes.width);

        var y = area.y;
        for (self.bars) |bar| {
            if (y >= lanes.bottom()) break;
            _ = buf.setString(area.x, y, text.truncate(bar.label, label_w), label_w, self.label_style);
            const rows = @min(self.thickness(bar), lanes.bottom() - y);
            self.renderBar(bar, s, .init(lanes.x, y, lanes.width, rows), buf);

            if (value_w > 0) {
                const shown = text.truncate(formatValue(bar.total(), &scratch), value_w);
                // Right-align the value in its gutter.
                _ = buf.setString(area.right() - text.width(shown), y, shown, value_w, self.value_style);
            }
            y +|= self.thickness(bar) +| self.bar_gap;
        }

        if (axis_rows == 0) return;
        const row = area.bottom() - 1;
        const zero = lanes.x + @as(u16, @intCast(s.zero / 8));
        if (s.lo < 0) {
            const low = formatValue(s.lo, &scratch);
            if (lanes.x + low.len < zero) _ = buf.setString(lanes.x, row, low, lanes.width, self.value_style);
        }
        _ = buf.setString(zero, row, "0", lanes.right() - @min(zero, lanes.right()), self.value_style);
        if (s.hi > 0) {
            const high = formatValue(s.hi, &scratch);
            const x = lanes.right() -| @as(u16, @intCast(high.len));
            if (x > zero + 1) _ = buf.setString(x, row, high, lanes.right() - x, self.value_style);
        }
    }

    /// Columns growing upwards, with a label row along the bottom.
    fn renderVertical(self: BarChart, area: Rect, buf: *Buffer) void {
        var has_labels = false;
        for (self.bars) |b| {
            if (b.label.len > 0) has_labels = true;
        }
        const label_rows: u16 = if (has_labels and area.height > 1) 1 else 0;
        const height = area.height - label_rows;
        const s = self.scale(height);

        var gutter: u16 = 0;
        if (self.show_axis) {
            const zero = area.y + height - @as(u16, @intCast(s.zero / 8));
            const ticks = [_]struct { i64, u16 }{ .{ s.hi, area.y }, .{ 0, if (s.lo < 0) zero -| 1 else area.y + height - 1 }, .{ s.lo, area.y + height - 1 } };
            var scratch: [24]u8 = undefined;
            for (ticks) |tick| gutter = @max(gutter, text.width(formatValue(tick[0], &scratch)));
            if (gutter + 1 >= area.width) return;
            var last: ?u16 = null;
            for (ticks) |tick| {
                if (last == tick[1]) continue;
                last = tick[1];
                const shown = formatValue(tick[0], &scratch);
                _ = buf.setString(area.x + gutter - text.width(shown), tick[1], shown, gutter, self.value_style);
            }
            gutter += 1;
        }

        var x = area.x + gutter;
        for (self.bars) |bar| {
            if (x >= area.right()) break;
            const columns = self.thickness(bar);
            self.renderBar(bar, s, .init(x, area.y, @min(columns, area.right() - x), height), buf);

            if (label_rows > 0) {
                // Labels may borrow the gap so they aren't cut to one cell.
                const room = @min(columns +| self.bar_gap, area.right() - x);
                _ = buf.setString(x, area.bottom() - 1, text.truncate(bar.label, room), room, self.label_style);
            }
            x +|= columns +| self.bar_gap;
        }
    }
};

const testing = std.testing;

test "horizontal bars scale to the largest value" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 3));
    defer buf.deinit();

    (BarChart{
        .bars = &.{ .{ .label = "a", .value = 10 }, .{ .label = "b", .value = 5 } },
        .show_values = false,
        .bar_gap = 0,
    }).render(buf.area, &buf);

    // Labels take 1 column plus a space, leaving 10 for the bar.
    try testing.expectEqualStrings("a", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(2, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(11, 0).bytes());
    // The second bar is half as long.
    try testing.expectEqualStrings("█", buf.getCell(6, 1).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(7, 1).bytes());
}

test "horizontal bars show values in a right-aligned gutter" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 16, 1));
    defer buf.deinit();

    (BarChart{ .bars = &.{.{ .label = "x", .value = 42 }} }).render(buf.area, &buf);

    try testing.expectEqualStrings("4", buf.getCell(14, 0).bytes());
    try testing.expectEqualStrings("2", buf.getCell(15, 0).bytes());
}

test "partial blocks give sub-cell precision" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    // Half of a 4-wide bar is two full blocks and no remainder.
    (BarChart{
        .bars = &.{.{ .value = 4 }},
        .max = 8,
        .show_values = false,
    }).render(buf.area, &buf);
    try testing.expectEqualStrings("█", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(2, 0).bytes());

    // One eighth of the way into the third cell.
    buf.reset();
    (BarChart{
        .bars = &.{.{ .value = 17 }},
        .max = 32,
        .show_values = false,
    }).render(buf.area, &buf);
    try testing.expectEqualStrings("▏", buf.getCell(2, 0).bytes());
}

test "vertical bars grow upward with a label row" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 3));
    defer buf.deinit();

    (BarChart{
        .bars = &.{ .{ .label = "a", .value = 2 }, .{ .label = "b", .value = 1 } },
        .direction = .vertical,
        .max = 2,
    }).render(buf.area, &buf);

    // Chart is 2 rows; the first bar is full, the second half.
    try testing.expectEqualStrings("█", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(0, 1).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(2, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(2, 1).bytes());
    // Labels sit on the bottom row.
    try testing.expectEqualStrings("a", buf.getCell(0, 2).bytes());
    try testing.expectEqualStrings("b", buf.getCell(2, 2).bytes());
}

test "a zero maximum does not divide by zero" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 6, 2));
    defer buf.deinit();
    (BarChart{ .bars = &.{ .{ .value = 0 }, .{ .value = 0 } } }).render(buf.area, &buf);
}

test "bars stop at the area edge" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 6, 1));
    defer buf.deinit();

    // Three bars in one row: only the first fits.
    (BarChart{
        .bars = &.{ .{ .value = 1 }, .{ .value = 1 }, .{ .value = 1 } },
        .show_values = false,
    }).render(buf.area, &buf);
}

const expectRender = @import("../testing.zig").expectRender;

test "bars below zero grow the other way" {
    const chart: BarChart = .{ .bars = &.{ .{ .label = "a", .value = 6 }, .{ .label = "b", .value = -3 } }, .bar_gap = 0, .show_axis = true };
    try expectRender(std.testing.allocator, 14, 3, chart, "a    ██████  6\nb ███       -3\n  -3 0    6");
    var columns = chart;
    columns.direction = .vertical;
    columns.bar_gap = 1;
    try expectRender(std.testing.allocator, 6, 4, columns, " 6 █\n 0 █\n-3   █\n   a b");
}

test "grouped and stacked parts" {
    const a = Style.default.withFg(.red);
    const b = Style.default.withFg(.blue);
    const parts = [_]BarPart{ .{ .value = 2, .style = a }, .{ .value = 4, .style = b } };
    var chart: BarChart = .{ .bars = &.{.{ .label = "x", .parts = &parts }}, .direction = .vertical };
    try expectRender(std.testing.allocator, 4, 5, chart, " █\n █\n██\n██\nx");
    chart.parts = .stacked;
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 2, 7));
    defer buf.deinit();
    chart.render(buf.area, &buf);
    try std.testing.expect(buf.getCell(0, 0).style.eql(b));
    try std.testing.expect(buf.getCell(0, 3).style.eql(b));
    try std.testing.expect(buf.getCell(0, 4).style.eql(a));
}

test "extreme values do not overflow" {
    const chart: BarChart = .{ .bars = &.{ .{ .value = std.math.maxInt(i64) }, .{ .value = std.math.minInt(i64) } }, .show_axis = true };
    for ([_]u16{ 1, 2, 9, 60 }) |w| {
        var buf = try Buffer.init(std.testing.allocator, .init(0, 0, w, 4));
        defer buf.deinit();
        chart.render(buf.area, &buf);
        var columns = chart;
        columns.direction = .vertical;
        columns.render(buf.area, &buf);
    }
}
