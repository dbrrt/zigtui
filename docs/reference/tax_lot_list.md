# TaxLotList

`TaxLotList`: per-acquisition tax lot breakdown showing holding period,
short-term vs long-term status, unrealized gain/loss, and harvestable loss.

![TaxLotList](../screenshots/tax_lot_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTaxLotList(s: *Stage) !void {
    try s.widget(zui.charts.TaxLotList{
        .title = "Pantry Tax Lots",
        .selected = 0,
        .lots = &.{
            .{ .acquired_date = "2024-01", .symbol = "WHT", .quantity = 60, .cost_basis = 542, .mark_price = 528, .days_held = 432 },
            .{ .acquired_date = "2024-08", .symbol = "CCK", .quantity = 35, .cost_basis = 89, .mark_price = 104, .days_held = 224 },
            .{ .acquired_date = "2024-12", .symbol = "OLV", .quantity = 45, .cost_basis = 74, .mark_price = 68, .days_held = 106 },
            .{ .acquired_date = "2025-02", .symbol = "COF", .quantity = 50, .cost_basis = 208, .mark_price = 225, .days_held = 49 },
        },
    });
}
```

## Reference

From [`src/widget/tax_lot_list.zig`](../../src/widget/tax_lot_list.zig).

```zig
pub const TaxLotList = struct {
    title: []const u8 = "Tax Lots",
    currency: []const u8 = "$",
    long_term_days: u32 = 365,
    lots: []const TaxLot = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No tax lots",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green),
    harvest_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    long_info_style: Style = Style.default.withFg(.magenta),
    short_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isLongTerm(self: TaxLotList, lot: TaxLot) bool;

    pub fn lotGainLoss(lot: TaxLot) f64;

    pub fn harvestableLoss(self: TaxLotList) f64;

    pub fn handleKey(self: *TaxLotList, key: Key) bool;

    pub fn handleMouse(self: *TaxLotList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TaxLotList, area: Rect, buf: *Buffer) void;
};

pub const TaxLot = struct {
    acquired_date: []const u8,
    symbol: []const u8,
    quantity: f64,
    cost_basis: f64,
    mark_price: f64,
    days_held: u32 = 0,
};
```
