# OrderBook

`OrderBook`: bid and ask price ladder with spread summary and cumulative or
per-level depth bars.

![OrderBook](../screenshots/order_book.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOrderBook(s: *Stage) !void {
    try s.widget(zui.charts.OrderBook{
        .symbol = "FLOUR/25KG",
        .asks = &.{
            .{ .price = 34.50, .size = 40 },
            .{ .price = 34.65, .size = 85 },
            .{ .price = 34.80, .size = 120 },
        },
        .bids = &.{
            .{ .price = 34.35, .size = 60 },
            .{ .price = 34.20, .size = 95 },
            .{ .price = 34.05, .size = 140 },
        },
    });
}
```

## Reference

From [`src/widget/order_book.zig`](../../src/widget/order_book.zig).

```zig
pub const OrderBook = struct {
    symbol: []const u8 = "",
    /// Ask levels ordered from best (lowest) ask upward.
    asks: []const BookLevel = &.{},
    /// Bid levels ordered from best (highest) bid downward.
    bids: []const BookLevel = &.{},
    decimals: u8 = 2,
    show_spread: bool = true,
    show_cumulative: bool = true,
    empty_text: []const u8 = "Empty order book",
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ask_danger_style: Style = Style.default.withFg(.red),
    bid_success_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: OrderBook, area: Rect, buf: *Buffer) void;
};

pub const BookLevel = struct {
    price: f64,
    size: f64,
};
```
