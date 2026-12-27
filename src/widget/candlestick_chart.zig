//! `CandlestickChart`: how a price moved in each period, with the volume.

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

pub const Candle = struct {
    open: f64,
    high: f64,
    low: f64,
    close: f64,
    volume: f64 = 0,
    /// Such as a date. Shown under the candle where there is room.
    label: []const u8 = "",
};

pub const CandlestickChart = struct {
    /// Oldest first.
    candles: []const Candle,
    /// Candles hidden at the end, to look back.
    skip: usize = 0,
    /// Blank columns between candles.
    gap: u16 = 1,
    /// Defaults to the range of the candles shown.
    y_bounds: ?[2]f64 = null,
    y_axis: ?Axis = .{},
    /// Bars for the volume in the lowest rows, 0 for none.
    volume_height: u16 = 2,
    up_style: Style = Style.default.withFg(.green),
    down_style: Style = Style.default.withFg(.red),
    axis_style: Style = Style.default.withDim(),

    /// The lines of a cell by what is in its upper and its lower half:
    /// nothing, a wick or the body.
    const symbols = [3][3][]const u8{ .{ " ", "╷", "╻" }, .{ "╵", "│", "╽" }, .{ "╹", "╿", "┃" } };

    fn shown(self: CandlestickChart, width: u16) []const Candle {
        const end = self.candles.len -| self.skip;
        const n = (@as(usize, width) + self.gap) / (@as(usize, self.gap) + 1);
        return self.candles[end -| n..end];
    }

    pub fn render(self: CandlestickChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        // The axis takes some width, so this is a few candles too many.
        const candidates = self.shown(area.width);
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        var labelled = false;
        for (candidates) |candle| {
            lo = @min(lo, @min(candle.low, @min(candle.open, candle.close)));
            hi = @max(hi, @max(candle.high, @max(candle.open, candle.close)));
            labelled = labelled or candle.label.len > 0;
        }
        const bounds = self.y_bounds orelse canvas.usableRange(lo, hi);
        const label_rows: u16 = @intFromBool(labelled and area.height > 3);
        var volume_rows = self.volume_height;
        if (area.height < volume_rows +| label_rows +| 3) volume_rows = 0;

        const frame: Chart = .{ .y_axis = self.y_axis, .axis_style = self.axis_style };
        const plot = frame.renderAxes(.init(area.x, area.y, area.width, area.height - label_rows - volume_rows), .{ 0, 1 }, bounds, buf);
        const candles = self.shown(plot.width);
        var most: f64 = 0;
        for (candles) |candle| most = @max(most, candle.volume);

        var free_from = plot.x;
        for (candles, 0..) |candle, i| {
            const x = plot.x + @as(u16, @intCast(i * (@as(usize, self.gap) + 1)));
            const st = if (candle.close >= candle.open) self.up_style else self.down_style;
            const wick = halves(candle.low, candle.high, plot, bounds);
            const body = halves(@min(candle.open, candle.close), @max(candle.open, candle.close), plot, bounds);
            for (0..plot.height) |row| {
                const top = part(row * 2, wick, body);
                const bottom = part(row * 2 + 1, wick, body);
                if (top + bottom > 0) _ = buf.setCell(x, plot.y + @as(u16, @intCast(row)), symbols[top][bottom], st);
            }
            if (volume_rows > 0 and most > 0) {
                const level: u32 = @intFromFloat(@round(canvas.position(candle.volume, .{ 0, most }) * @as(f64, @floatFromInt(@as(u32, volume_rows) * 8))));
                bars.draw(buf, .init(x, plot.bottom(), 1, volume_rows), .up, 0, level, st);
            }
            if (label_rows > 0 and candle.label.len > 0 and x >= free_from and text.width(candle.label) <= area.right() - x)
                free_from = buf.setString(x, area.bottom() - 1, candle.label, area.right() - x, self.axis_style) + 1;
        }
    }

    /// First and last half row from the top that a range covers.
    fn halves(lo: f64, hi: f64, plot: Rect, bounds: [2]f64) [2]usize {
        const last: f64 = @floatFromInt(@as(u32, plot.height) * 2 - 1);
        return .{
            @intFromFloat(@round((1 - canvas.position(hi, bounds)) * last)),
            @intFromFloat(@round((1 - canvas.position(lo, bounds)) * last)),
        };
    }

    fn part(half: usize, wick: [2]usize, body: [2]usize) usize {
        if (half >= body[0] and half <= body[1]) return 2;
        return @intFromBool(half >= wick[0] and half <= wick[1]);
    }
};

test "candles with volume and labels" {
    const testing = std.testing;
    var chart: CandlestickChart = .{
        .candles = &.{
            .{ .open = 2, .close = 5, .low = 0, .high = 7, .volume = 4, .label = "Mon" },
            .{ .open = 5, .close = 5, .low = 3, .high = 6, .volume = 2, .label = "Tue" },
            .{ .open = 6, .close = 1, .low = 1, .high = 6, .volume = 1, .label = "Wed" },
        },
        .volume_height = 1,
        .y_axis = null,
    };
    try @import("../testing.zig").expectRender(testing.allocator, 7, 6, chart,
        \\│ ╷ ╻
        \\┃ ╿ ┃
        \\┃ ╵ ┃
        \\│   ╹
        \\█ ▄ ▂
        \\Mon Wed
    );
    chart.skip = 1;
    try testing.expectEqual(1, chart.shown(1).len);
    try testing.expectEqualStrings("Tue", chart.shown(1)[0].label);
    chart.y_axis = .{};
    chart.skip = 9;
    for (0..9) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        chart.render(buf.area, &buf);
        chart.skip = if (chart.skip == 9) 0 else 9;
    };
}
