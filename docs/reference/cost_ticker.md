# CostTicker

`CostTicker`: live session spend against a budget, with token throughput
and prompt-cache hit rate.

![CostTicker](../screenshots/cost_ticker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCostTicker(s: *Stage) !void {
    try s.widget(zui.ai.CostTicker{
        .spent = 1.42,
        .budget = 5.00,
        .tokens_per_sec = 86.4,
        .cache_hit_pct = 78,
    });
}
```

## Reference

From [`src/widget/cost_ticker.zig`](../../src/widget/cost_ticker.zig).

```zig
pub const CostTicker = struct {
    title: []const u8 = "Spend",
    currency: []const u8 = "$",
    spent: f64 = 0,
    /// Optional spending cap; `0` disables budget percentage and gauge.
    budget: f64 = 0,
    tokens_per_sec: f64 = 0,
    cache_hit_pct: u8 = 0,
    /// Budget percentage at which `!` warning appears.
    warning_pct: u8 = 80,
    show_bar: bool = true,
    show_cache: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    value_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    bar_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),

    /// Percentage of `budget` spent, capped at 999.
    pub fn percent(self: CostTicker) u16;

    pub fn render(self: CostTicker, area: Rect, buf: *Buffer) void;
};
```
