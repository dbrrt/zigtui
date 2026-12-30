# CostBreakdown

`CostBreakdown`: cloud and service spend table comparing month-to-date cost
and forecast against budget with spike alerts.

![CostBreakdown](../screenshots/cost_breakdown.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCostBreakdown(s: *Stage) !void {
    try s.widget(zui.ops.CostBreakdown{
        .selected = 0,
        .items = &.{
            .{ .service = "pos-cluster", .mtd_usd = 1_420, .forecast_usd = 1_890, .budget_usd = 2_000 },
            .{ .service = "orders-pg", .mtd_usd = 980, .forecast_usd = 1_340, .budget_usd = 1_200 },
            .{ .service = "menu-cdn", .mtd_usd = 210, .forecast_usd = 275, .budget_usd = 500 },
            .{ .service = "audit-s3", .mtd_usd = 340, .forecast_usd = 410, .budget_usd = 450 },
        },
    });
}
```

## Reference

From [`src/widget/cost_breakdown.zig`](../../src/widget/cost_breakdown.zig).

```zig
pub const CostBreakdown = struct {
    items: []const ServiceCost = &.{},
    show_header: bool = true,
    show_forecast: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No cost entries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    near_warning_style: Style = Style.default.withFg(.yellow),
    over_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Service row picked with Enter or double-click, once.
    pub fn takePicked(self: *CostBreakdown) ?usize;

    pub fn handleKey(self: *CostBreakdown, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *CostBreakdown, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CostBreakdown, area: Rect, buf: *Buffer) void;
};

pub const ServiceCost = struct {
    service: []const u8,
    mtd_usd: f64 = 0,
    forecast_usd: f64 = 0,
    budget_usd: f64 = 0,
};
```
