# CashflowLadder

`CashflowLadder`: dated treasury inflows, outflows, and cumulative liquidity
balance bars plotted against a minimum-reserve threshold line.

![CashflowLadder](../screenshots/cashflow_ladder.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCashflowLadder(s: *Stage) !void {
    try s.widget(zui.charts.CashflowLadder{
        .title = "Roastery Liquidity Ladder",
        .opening_balance = 68000,
        .min_reserve = 50000,
        .selected = 2,
        .rungs = &.{
            .{ .date = "T+1d", .inflow = 16000, .outflow = 9000 },
            .{ .date = "T+7d", .inflow = 11000, .outflow = 24000 },
            .{ .date = "T+14d", .inflow = 7000, .outflow = 23000 },
            .{ .date = "T+30d", .inflow = 29000, .outflow = 10000 },
        },
    });
}
```

## Reference

From [`src/widget/cashflow_ladder.zig`](../../src/widget/cashflow_ladder.zig).

```zig
pub const CashflowLadder = struct {
    title: []const u8 = "Cashflow Ladder",
    currency: []const u8 = "$",
    opening_balance: f64 = 0,
    min_reserve: f64 = 0,
    rungs: []const CashflowRung = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No cashflows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inflow_success_style: Style = Style.default.withFg(.green),
    outflow_danger_style: Style = Style.default.withFg(.red),
    balance_accent_style: Style = Style.default.withFg(.cyan),
    breach_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn netFlow(rung: CashflowRung) f64;

    pub fn closingBalanceAt(self: CashflowLadder, idx: usize) f64;

    pub fn lowestBalance(self: CashflowLadder) f64;

    pub fn handleKey(self: *CashflowLadder, key: Key) bool;

    pub fn handleMouse(self: *CashflowLadder, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CashflowLadder, area: Rect, buf: *Buffer) void;
};

pub const CashflowRung = struct {
    date: []const u8,
    inflow: f64 = 0,
    outflow: f64 = 0,
};
```
