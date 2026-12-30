# RiskHeatmap

`RiskHeatmap`: spot-shock vs volatility-shock 2D scenario P&L stress matrix
highlighting tail-risk drawdown cells and favorable shock regimes.

![RiskHeatmap](../screenshots/risk_heatmap.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRiskHeatmap(s: *Stage) !void {
    try s.widget(zui.charts.RiskHeatmap{
        .title = "Cocoa Hedge Stress ($k)",
        .spot_shocks = &.{ "-10%", "-5%", "0%", "+5%", "+10%" },
        .vol_shocks = &.{ "+10v", "+5v", "0v", "-5v" },
        .unit = "k",
        .selected_row = 1,
        .selected_col = 3,
        .pnl_grid = &.{
            &.{ -32, -17, -4, 11, 25 },
            &.{ -26, -12, -1, 13, 27 },
            &.{ -21, -9, 0, 14, 28 },
            &.{ -16, -6, 2, 16, 30 },
        },
    });
}
```

## Reference

From [`src/widget/risk_heatmap.zig`](../../src/widget/risk_heatmap.zig).

```zig
pub const RiskHeatmap = struct {
    title: []const u8 = "Risk Stress Grid",
    spot_shocks: []const []const u8 = &.{ "-10%", "-5%", "0%", "+5%", "+10%" },
    vol_shocks: []const []const u8 = &.{ "+10v", "+5v", "0v", "-5v" },
    /// Scenario P&L table (`pnl_grid[vol_row][spot_col]`).
    pnl_grid: []const []const f64 = &.{},
    unit: []const u8 = "k",
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No scenarios",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green).withBold(),
    mild_warning_style: Style = Style.default.withFg(.yellow),
    tail_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_muted_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pnlAt(self: RiskHeatmap, r: usize, c: usize) f64;

    pub fn worstLoss(self: RiskHeatmap) f64;

    pub fn handleKey(self: *RiskHeatmap, key: Key) bool;

    pub fn handleMouse(self: *RiskHeatmap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RiskHeatmap, area: Rect, buf: *Buffer) void;
};
```
