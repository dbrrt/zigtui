# HeikinAshiChart

`HeikinAshiChart`: smoothed averaged-bar candlesticks (`HA-Open`, `HA-High`,
`HA-Low`, `HA-Close`) highlighting sustained momentum and reversal wicks.

![HeikinAshiChart](../screenshots/heikin_ashi_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHeikinAshiChart(s: *Stage) !void {
    try s.widget(zui.charts.HeikinAshiChart{
        .title = "Durum Wheat Heikin-Ashi",
        .selected = 8,
        .candles = &.{
            .{ .open = 510, .high = 516, .low = 508, .close = 514 },
            .{ .open = 514, .high = 522, .low = 513, .close = 520 },
            .{ .open = 520, .high = 529, .low = 519, .close = 527 },
            .{ .open = 527, .high = 535, .low = 526, .close = 533 },
            .{ .open = 533, .high = 538, .low = 529, .close = 531 },
            .{ .open = 531, .high = 533, .low = 521, .close = 523 },
            .{ .open = 523, .high = 525, .low = 514, .close = 516 },
            .{ .open = 516, .high = 524, .low = 515, .close = 523 },
            .{ .open = 523, .high = 532, .low = 522, .close = 530 },
            .{ .open = 530, .high = 540, .low = 529, .close = 538 },
            .{ .open = 538, .high = 545, .low = 536, .close = 543 },
        },
    });
}
```

## Reference

From [`src/widget/heikin_ashi_chart.zig`](../../src/widget/heikin_ashi_chart.zig).

```zig
pub const HeikinAshiChart = struct {
    title: []const u8 = "Heikin-Ashi",
    candles: []const HaCandle = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No candles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bull_success_style: Style = Style.default.withFg(.green).withBold(),
    bear_danger_style: Style = Style.default.withFg(.red).withBold(),
    wick_muted_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn transform(self: HeikinAshiChart, out: *[max_bars]HaCandle) usize;

    pub fn handleKey(self: *HeikinAshiChart, key: Key) bool;

    pub fn handleMouse(self: *HeikinAshiChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HeikinAshiChart, area: Rect, buf: *Buffer) void;
};

pub const HaCandle = struct {
    open: f64,
    high: f64,
    low: f64,
    close: f64,
};
```
