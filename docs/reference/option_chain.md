# OptionChain

`OptionChain`: strike-centered straddle table pairing call and put bid/ask
quotes, implied volatility, volume, and open interest around spot.

![OptionChain](../screenshots/option_chain.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOptionChain(s: *Stage) !void {
    try s.widget(zui.charts.OptionChain{
        .title = "Cocoa Jul",
        .expiry = "45D",
        .spot_price = 100.0,
        .selected_row = 2,
        .strikes = &.{
            .{ .strike = 90, .call_bid = 11.4, .call_ask = 11.8, .call_iv = 26, .call_oi = 640, .put_bid = 1.1, .put_ask = 1.3, .put_iv = 27, .put_oi = 980 },
            .{ .strike = 95, .call_bid = 7.2, .call_ask = 7.5, .call_iv = 24, .call_oi = 1120, .put_bid = 2.0, .put_ask = 2.2, .put_iv = 25, .put_oi = 1340 },
            .{ .strike = 100, .call_bid = 3.8, .call_ask = 4.1, .call_iv = 22, .call_oi = 2190, .put_bid = 3.7, .put_ask = 4.0, .put_iv = 22, .put_oi = 2050 },
            .{ .strike = 105, .call_bid = 1.7, .call_ask = 1.9, .call_iv = 23, .call_oi = 1540, .put_bid = 6.6, .put_ask = 6.9, .put_iv = 24, .put_oi = 890 },
            .{ .strike = 110, .call_bid = 0.7, .call_ask = 0.9, .call_iv = 25, .call_oi = 930, .put_bid = 10.5, .put_ask = 10.9, .put_iv = 26, .put_oi = 510 },
        },
    });
}
```

## Reference

From [`src/widget/option_chain.zig`](../../src/widget/option_chain.zig).

```zig
pub const OptionChain = struct {
    title: []const u8 = "Option Chain",
    expiry: []const u8 = "30D",
    spot_price: f64 = 100.0,
    strikes: []const OptionStrikeRow = &.{},
    selected_row: usize = 0,
    selected_put: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No strikes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    itm_success_style: Style = Style.default.withFg(.green),
    otm_muted_style: Style = Style.default.withDim(),
    atm_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    strike_info_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn atmIndex(self: OptionChain) usize;

    pub fn handleKey(self: *OptionChain, key: Key) bool;

    pub fn handleMouse(self: *OptionChain, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OptionChain, area: Rect, buf: *Buffer) void;
};

pub const OptionStrikeRow = struct {
    strike: f64,
    call_bid: f64,
    call_ask: f64,
    call_iv: f64 = 0,
    call_vol: u32 = 0,
    call_oi: u32 = 0,
    put_bid: f64,
    put_ask: f64,
    put_iv: f64 = 0,
    put_vol: u32 = 0,
    put_oi: u32 = 0,
};
```
