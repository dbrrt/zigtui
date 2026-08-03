//! `BarChart`: labeled bars, horizontal or vertical, with sub-cell
//! precision from the eighth-block characters.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Partial blocks growing rightwards, for horizontal bars.
const right_eighths = [_][]const u8{ "", "▏", "▎", "▍", "▌", "▋", "▊", "▉" };
/// Partial blocks growing upwards, for vertical bars.
const up_eighths = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇" };

pub const Bar = struct {
    label: []const u8 = "",
    value: u64,
    /// Overrides `BarChart.bar_style` for this bar.
    style: ?Style = null,
};

pub const BarChart = struct {
    bars: []const Bar,
    /// Value mapped to a full-length bar. Defaults to the largest bar.
    max: ?u64 = null,
    direction: enum { horizontal, vertical } = .horizontal,
    /// Thickness of each bar: columns when vertical, rows when horizontal.
    bar_width: u16 = 1,
    /// Blank cells between adjacent bars.
    bar_gap: u16 = 1,
    style: Style = .{},
    bar_style: Style = .{},
    label_style: Style = .{},
    value_style: Style = Style.default.withDim(),
    show_values: bool = true,

    pub fn render(self: BarChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.bars.len == 0) return;
        switch (self.direction) {
            .horizontal => self.renderHorizontal(area, buf),
            .vertical => self.renderVertical(area, buf),
        }
    }

    fn resolveMax(self: BarChart) u64 {
        if (self.max) |m| return @max(m, 1);
        var m: u64 = 0;
        for (self.bars) |b| m = @max(m, b.value);
        return @max(m, 1);
    }

    fn formatValue(value: u64, out: []u8) []const u8 {
        return std.fmt.bufPrint(out, "{d}", .{value}) catch out[0..0];
    }

    /// Rows of `label ████▌ 42`, one bar per row.
    fn renderHorizontal(self: BarChart, area: Rect, buf: *Buffer) void {
        const max = self.resolveMax();

        // Reserve label and value gutters, capped so the bar keeps room.
        var label_w: u16 = 0;
        var value_w: u16 = 0;
        var scratch: [24]u8 = undefined;
        for (self.bars) |b| {
            label_w = @max(label_w, text.width(b.label));
            if (self.show_values)
                value_w = @max(value_w, text.width(formatValue(b.value, &scratch)));
        }
        label_w = @min(label_w, area.width / 3);
        value_w = @min(value_w, area.width / 4);

        const label_gutter = if (label_w > 0) label_w + 1 else 0;
        const value_gutter = if (value_w > 0) value_w + 1 else 0;
        const bar_span = area.width -| label_gutter -| value_gutter;
        if (bar_span == 0) return;

        var y = area.y;
        for (self.bars) |bar| {
            if (y >= area.bottom()) break;

            if (label_w > 0)
                _ = buf.setString(area.x, y, text.truncate(bar.label, label_w), label_w, self.label_style);

            const bar_x = area.x + label_gutter;
            const eighths: u32 = @intCast(@min(
                @as(u64, bar_span) * 8,
                @as(u64, bar.value) * bar_span * 8 / max,
            ));
            const full = eighths / 8;
            const partial = eighths % 8;
            const st = bar.style orelse self.bar_style;

            // The bar may be `bar_width` rows thick.
            var row: u16 = 0;
            while (row < self.bar_width and y + row < area.bottom()) : (row += 1) {
                var i: u16 = 0;
                while (i < full and bar_x + i < area.right()) : (i += 1)
                    _ = buf.setCell(bar_x + i, y + row, "█", st);
                if (partial > 0 and bar_x + full < area.right())
                    _ = buf.setCell(bar_x + @as(u16, @intCast(full)), y + row, right_eighths[partial], st);
            }

            if (value_w > 0) {
                const vs = formatValue(bar.value, &scratch);
                const shown = text.truncate(vs, value_w);
                // Right-align the value in its gutter.
                const vx = area.right() - value_w + (value_w -| text.width(shown));
                _ = buf.setString(vx, y, shown, value_w, self.value_style);
            }

            y += self.bar_width + self.bar_gap;
        }
    }

    /// Columns growing upwards, with a label row along the bottom.
    fn renderVertical(self: BarChart, area: Rect, buf: *Buffer) void {
        const max = self.resolveMax();

        var has_labels = false;
        for (self.bars) |b| {
            if (b.label.len > 0) has_labels = true;
        }
        const label_rows: u16 = if (has_labels and area.height > 1) 1 else 0;
        const chart_h = area.height - label_rows;
        if (chart_h == 0) return;

        const total_levels: u32 = @as(u32, chart_h) * 8;
        const slot = @max(self.bar_width, 1);

        var x = area.x;
        for (self.bars) |bar| {
            if (x >= area.right()) break;

            const eighths: u32 = @intCast(@min(
                @as(u64, total_levels),
                @as(u64, bar.value) * total_levels / max,
            ));
            const st = bar.style orelse self.bar_style;

            var col: u16 = 0;
            while (col < slot and x + col < area.right()) : (col += 1) {
                var row: u16 = 0;
                while (row < chart_h) : (row += 1) {
                    const from_bottom = chart_h - 1 - row;
                    const level = std.math.clamp(
                        @as(i64, eighths) - @as(i64, @as(u32, from_bottom) * 8),
                        0,
                        8,
                    );
                    const symbol = if (level == 8) "█" else up_eighths[@intCast(level)];
                    _ = buf.setCell(x + col, area.y + row, symbol, st);
                }
            }

            if (label_rows > 0) {
                // Labels may borrow the gap so they aren't cut to one cell.
                const room = @min(slot + self.bar_gap, area.right() -| x);
                const shown = text.truncate(bar.label, room);
                _ = buf.setString(x, area.bottom() - 1, shown, room, self.label_style);
            }

            x += slot + self.bar_gap;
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
