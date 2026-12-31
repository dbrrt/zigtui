# PortfolioWeights

`PortfolioWeights`: target vs actual allocation bars with drift percentages
and actionable `BUY` / `TRIM` / `HOLD` rebalance trade hints.

![PortfolioWeights](../screenshots/portfolio_weights.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPortfolioWeights(s: *Stage) !void {
    try s.widget(zui.charts.PortfolioWeights{
        .title = "Pantry Basket Weights",
        .drift_band_pct = 2.0,
        .selected = 0,
        .holdings = &.{
            .{ .symbol = "WHEAT", .actual_pct = 33.8, .target_pct = 28.0 },
            .{ .symbol = "COCOA", .actual_pct = 19.4, .target_pct = 24.0 },
            .{ .symbol = "OLIVE", .actual_pct = 24.6, .target_pct = 24.0 },
            .{ .symbol = "COFFEE", .actual_pct = 22.2, .target_pct = 24.0 },
        },
    });
}
```

## Reference

From [`src/widget/portfolio_weights.zig`](../../src/widget/portfolio_weights.zig).

```zig
pub const PortfolioWeights = struct {
    title: []const u8 = "Portfolio Weights",
    drift_band_pct: f64 = 2.0,
    holdings: []const WeightHolding = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No holdings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    actual_accent_style: Style = Style.default.withFg(.cyan),
    buy_success_style: Style = Style.default.withFg(.green).withBold(),
    trim_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_muted_style: Style = Style.default.withDim(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn driftPct(h: WeightHolding) f64;

    pub fn actionFor(self: PortfolioWeights, h: WeightHolding) RebalanceAction;

    pub fn handleKey(self: *PortfolioWeights, key: Key) bool;

    pub fn handleMouse(self: *PortfolioWeights, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PortfolioWeights, area: Rect, buf: *Buffer) void;
};

pub const RebalanceAction = enum {
    buy,
    trim,
    hold,
};

pub const WeightHolding = struct {
    symbol: []const u8,
    actual_pct: f64,
    target_pct: f64,
};
```
