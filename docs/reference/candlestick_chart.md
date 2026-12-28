# CandlestickChart

`CandlestickChart`: how a price moved in each period, with the volume.

![CandlestickChart](../screenshots/candlestick_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCandlestickChart(s: *Stage) !void {
    const candles = try s.once(@as([17]zui.Candle, undefined));
    var price: f64 = 20;
    for (candles, 0..) |*candle, i| {
        const t: f64 = @floatFromInt(i);
        const close = price + 3 * @sin(t * 0.9) + 0.4;
        candle.* = .{ .open = price, .close = close, .high = @max(price, close) + 1 + @mod(t, 3) * 0.5, .low = @min(price, close) - 1 - @mod(t, 2), .volume = 4 + @mod(t * 7, 9) };
        price = close;
    }
    candles[0].label = "Mar";
    candles[8].label = "Apr";
    try s.widget(zui.CandlestickChart{ .candles = candles });
}
```

## Reference

From [`src/widget/candlestick_chart.zig`](../../src/widget/candlestick_chart.zig).

```zig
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

    pub fn render(self: CandlestickChart, area: Rect, buf: *Buffer) void;
};

pub const Candle = struct {
    open: f64,
    high: f64,
    low: f64,
    close: f64,
    volume: f64 = 0,
    /// Such as a date. Shown under the candle where there is room.
    label: []const u8 = "",
};
```
