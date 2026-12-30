# DepthChart

`DepthChart`: mirrored cumulative order-book bid and ask liquidity walls
converging on the mid-market spread price.

![DepthChart](../screenshots/depth_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDepthChart(s: *Stage) !void {
    try s.widget(zui.charts.DepthChart{
        .title = "Toyosu Tuna Book ($/kg)",
        .selected = 4,
        .bids = &.{
            .{ .price = 184, .size = 14 },
            .{ .price = 183, .size = 22 },
            .{ .price = 182, .size = 34 },
            .{ .price = 181, .size = 48 },
            .{ .price = 180, .size = 66 },
            .{ .price = 179, .size = 82 },
        },
        .asks = &.{
            .{ .price = 186, .size = 16 },
            .{ .price = 187, .size = 26 },
            .{ .price = 188, .size = 38 },
            .{ .price = 189, .size = 52 },
            .{ .price = 190, .size = 70 },
            .{ .price = 191, .size = 88 },
        },
    });
}
```

## Reference

From [`src/widget/depth_chart.zig`](../../src/widget/depth_chart.zig).

```zig
pub const DepthChart = struct {
    title: []const u8 = "Market Depth",
    /// Bid levels ordered best-bid-first (descending price) or any order.
    bids: []const DepthLevel = &.{},
    /// Ask levels ordered best-ask-first (ascending price) or any order.
    asks: []const DepthLevel = &.{},
    /// Selected column index across `[0, bids.len + asks.len)`.
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No book depth",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bid_success_style: Style = Style.default.withFg(.green),
    ask_danger_style: Style = Style.default.withFg(.red),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn midPrice(self: DepthChart) f64;

    pub fn handleKey(self: *DepthChart, key: Key) bool;

    pub fn handleMouse(self: *DepthChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DepthChart, area: Rect, buf: *Buffer) void;
};

pub const DepthLevel = struct {
    price: f64,
    size: f64,
};
```
