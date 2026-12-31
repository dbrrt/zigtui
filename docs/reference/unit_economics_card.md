# UnitEconomicsCard

`UnitEconomicsCard`: FinOps efficiency card correlating cloud spend per `1k`
requests, per tenant, or per GB ingested with budget comparison and trends.

![UnitEconomicsCard](../screenshots/unit_economics_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawUnitEconomicsCard(s: *Stage) !void {
    try s.widget(zui.ops.UnitEconomicsCard{
        .card_title = "FinOps: bistro-cloud",
        .monthly_run_rate = "$38.4k/mo",
        .metrics = &.{
            .{ .unit_label = "$ / 1k orders", .current_cost = "$0.14", .target_cost = "$0.16", .trend_delta = "-8%", .spark = "█▓▒░", .trend = .improving },
            .{ .unit_label = "$ / location", .current_cost = "$42.10", .target_cost = "$45.00", .trend_delta = "-3%", .spark = "▓▓▒▒", .trend = .improving },
            .{ .unit_label = "$ / GB logs", .current_cost = "$0.62", .target_cost = "$0.45", .trend_delta = "+14%", .spark = "░▒▓█", .trend = .regressing },
            .{ .unit_label = "$ / 1M menu req", .current_cost = "$0.09", .target_cost = "$0.09", .trend_delta = "0%", .spark = "▒▒▒▒", .trend = .flat },
        },
    });
}
```

## Reference

From [`src/widget/unit_economics_card.zig`](../../src/widget/unit_economics_card.zig).

```zig
pub const UnitEconomicsCard = struct {
    card_title: []const u8 = "FinOps Unit Economics",
    monthly_run_rate: []const u8 = "$42.8k/mo",
    metrics: []const UnitCostMetricRow = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_targets: bool = true,
    show_sparklines: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unit-cost metrics configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    improving_success_style: Style = Style.default.withFg(.green).withBold(),
    flat_info_style: Style = Style.default.withFg(.cyan),
    regressing_danger_style: Style = Style.default.withFg(.red).withBold(),
    target_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn regressingCount(self: UnitEconomicsCard) usize;

    pub fn takeDrill(self: *UnitEconomicsCard) ?usize;

    pub fn handleKey(self: *UnitEconomicsCard, key: Key) bool;

    pub fn handleMouse(self: *UnitEconomicsCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: UnitEconomicsCard, area: Rect, buf: *Buffer) void;
};

pub const CostTrendDir = enum {
    improving,
    flat,
    regressing,
};

pub const UnitCostMetricRow = struct {
    unit_label: []const u8,
    current_cost: []const u8,
    target_cost: []const u8,
    trend_delta: []const u8 = "-4%",
    spark: []const u8 = "▓▒░░",
    trend: CostTrendDir = .improving,
};
```
