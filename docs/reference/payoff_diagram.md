# PayoffDiagram

`PayoffDiagram`: multi-leg options P&L curve at expiry and `T+0` with `$0`
breakeven baseline, underlying spot line, and interactive price cursor.

![PayoffDiagram](../screenshots/payoff_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPayoffDiagram(s: *Stage) !void {
    try s.widget(zui.charts.PayoffDiagram{
        .title = "Wheat Harvest Collar",
        .spot_price = 100,
        .selected_step = 21,
        .legs = &.{
            .{ .kind = .call, .strike = 95, .premium = 7.5, .quantity = 1 },
            .{ .kind = .call, .strike = 110, .premium = 2.2, .quantity = -1 },
            .{ .kind = .put, .strike = 90, .premium = 2.0, .quantity = -1 },
        },
    });
}
```

## Reference

From [`src/widget/payoff_diagram.zig`](../../src/widget/payoff_diagram.zig).

```zig
pub const PayoffDiagram = struct {
    title: []const u8 = "Options Payoff",
    legs: []const OptionLeg = &.{},
    spot_price: f64 = 100.0,
    /// Smooth extrinsic `T+0` time-value scale (`0` hides `T+0` curve).
    extrinsic_scale: f64 = 0.35,
    selected_step: usize = 16,
    show_header: bool = true,
    empty_text: []const u8 = "No legs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    profit_success_style: Style = Style.default.withFg(.green).withBold(),
    loss_danger_style: Style = Style.default.withFg(.red).withBold(),
    t0_info_style: Style = Style.default.withFg(.cyan),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn expiryPnl(self: PayoffDiagram, price: f64) f64;

    pub fn handleKey(self: *PayoffDiagram, key: Key) bool;

    pub fn handleMouse(self: *PayoffDiagram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PayoffDiagram, area: Rect, buf: *Buffer) void;
};

pub const OptionKind = enum {
    call,
    put,
};

pub const OptionLeg = struct {
    kind: OptionKind = .call,
    strike: f64,
    premium: f64,
    /// Positive for long contracts, negative for short/written contracts.
    quantity: f64 = 1.0,
};
```
