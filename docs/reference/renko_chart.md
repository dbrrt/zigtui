# RenkoChart

`RenkoChart`: time-independent fixed-size diagonal price bricks filtering
intra-trend noise into clean bullish (`█`) and bearish (`▒`) reversals.

![RenkoChart](../screenshots/renko_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRenkoChart(s: *Stage) !void {
    try s.widget(zui.charts.RenkoChart{
        .title = "Cocoa Futures Renko",
        .brick_size = 2.0,
        .selected = 7,
        .prices = &.{ 88, 90.4, 92.6, 95.1, 96.8, 94.2, 91.8, 94.5, 97.2, 100.4, 103.1, 100.6, 98.1, 101.2, 104.5 },
    });
}
```

## Reference

From [`src/widget/renko_chart.zig`](../../src/widget/renko_chart.zig).

```zig
pub const RenkoChart = struct {
    title: []const u8 = "Renko",
    prices: []const f64 = &.{},
    brick_size: f64 = 1.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No bricks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn buildBricks(self: RenkoChart, out: *[max_bricks]RenkoBrick) usize;

    pub fn handleKey(self: *RenkoChart, key: Key) bool;

    pub fn handleMouse(self: *RenkoChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RenkoChart, area: Rect, buf: *Buffer) void;
};

pub const RenkoBrick = struct {
    low: f64,
    high: f64,
    up: bool,
};
```
