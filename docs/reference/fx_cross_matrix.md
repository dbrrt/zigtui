# FxCrossMatrix

`FxCrossMatrix`: currency-pair cross-rate matrix (`USD`, `EUR`, `JPY`,
`GBP`, `CHF`, etc.) with 24-hour basis-point direction shading and 2D cursor.

![FxCrossMatrix](../screenshots/fx_cross_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFxCrossMatrix(s: *Stage) !void {
    try s.widget(zui.charts.FxCrossMatrix{
        .title = "Import FX Crosses",
        .currencies = &.{ "USD", "EUR", "JPY", "GBP", "CHF" },
        .usd_rates = &.{ 1.0, 0.92, 153.8, 0.79, 0.88 },
        .usd_change_bps = &.{ 0, 21, -38, 14, 9 },
        .selected_base = 1,
        .selected_quote = 0,
    });
}
```

## Reference

From [`src/widget/fx_cross_matrix.zig`](../../src/widget/fx_cross_matrix.zig).

```zig
pub const FxCrossMatrix = struct {
    title: []const u8 = "FX Cross Matrix",
    currencies: []const []const u8 = &.{},
    /// Units of currency `i` per 1 USD (so `base -> quote` is `usd_rates[quote] / usd_rates[base]`).
    usd_rates: []const f64 = &.{},
    /// 24h strength of currency `i` vs USD in basis points (`pair bps = bps[base] - bps[quote]`).
    usd_change_bps: []const f64 = &.{},
    selected_base: usize = 0,
    selected_quote: usize = 1,
    show_header: bool = true,
    empty_text: []const u8 = "No currencies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green),
    down_danger_style: Style = Style.default.withFg(.red),
    diag_muted_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pairCount(self: FxCrossMatrix) usize;

    pub fn crossRate(self: FxCrossMatrix, base: usize, quote: usize) f64;

    pub fn pairChangeBps(self: FxCrossMatrix, base: usize, quote: usize) f64;

    pub fn handleKey(self: *FxCrossMatrix, key: Key) bool;

    pub fn handleMouse(self: *FxCrossMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FxCrossMatrix, area: Rect, buf: *Buffer) void;
};
```
