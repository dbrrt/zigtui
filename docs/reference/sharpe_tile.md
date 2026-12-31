# SharpeTile

`SharpeTile`: risk-adjusted return summary card pairing `Sharpe`, `Sortino`,
`Calmar`, annualized return, annualized volatility, and equity sparkline.

![SharpeTile](../screenshots/sharpe_tile.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSharpeTile(s: *Stage) !void {
    try s.widget(zui.charts.SharpeTile{
        .title = "Commodity Harvest Fund",
        .sharpe = 1.92,
        .sortino = 2.58,
        .calmar = 1.71,
        .annual_return_pct = 18.6,
        .annual_vol_pct = 9.3,
        .max_dd_pct = -10.9,
        .selected_metric = 0,
        .equity_curve = &.{ 100, 102, 105, 104, 108, 111, 109, 114, 118, 117, 122, 126, 129 },
    });
}
```

## Reference

From [`src/widget/sharpe_tile.zig`](../../src/widget/sharpe_tile.zig).

```zig
pub const SharpeTile = struct {
    title: []const u8 = "Risk-Adjusted Return",
    sharpe: f64 = 0,
    sortino: f64 = 0,
    calmar: f64 = 0,
    annual_return_pct: f64 = 0,
    annual_vol_pct: f64 = 0,
    max_dd_pct: f64 = 0,
    equity_curve: []const f64 = &.{},
    selected_metric: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    spark_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn grade(sharpe_ratio: f64) []const u8;

    pub fn handleKey(self: *SharpeTile, key: Key) bool;

    pub fn handleMouse(self: *SharpeTile, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SharpeTile, area: Rect, buf: *Buffer) void;
};
```
