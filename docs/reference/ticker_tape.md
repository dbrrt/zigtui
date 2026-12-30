# TickerTape

`TickerTape`: multi-symbol market quote table with price, direction arrow,
percent change, and inline mini sparkline bars.

![TickerTape](../screenshots/ticker_tape.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTickerTape(s: *Stage) !void {
    try s.widget(zui.charts.TickerTape{
        .selected = 0,
        .quotes = &.{
            .{ .symbol = "WHEAT", .price = 612.50, .change_pct = 2.35, .history = &.{ 595, 598, 602, 601, 608, 612.5 } },
            .{ .symbol = "NORI", .price = 48.20, .change_pct = -1.15, .history = &.{ 49.4, 49.1, 48.8, 48.9, 48.5, 48.2 } },
            .{ .symbol = "YUZU", .price = 129.80, .change_pct = 4.10, .history = &.{ 121, 123, 124, 126, 128, 129.8 } },
            .{ .symbol = "MATCHA", .price = 84.00, .change_pct = 0.00, .history = &.{ 84, 83.9, 84.1, 84, 84, 84 } },
        },
    });
}
```

## Reference

From [`src/widget/ticker_tape.zig`](../../src/widget/ticker_tape.zig).

```zig
pub const TickerTape = struct {
    quotes: []const TickerQuote = &.{},
    decimals: u8 = 2,
    show_sparkline: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No quotes",
    focused: bool = true,
    style: Style = .{},
    symbol_title_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green),
    down_danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Quote index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TickerTape) ?usize;

    pub fn handleKey(self: *TickerTape, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TickerTape, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TickerTape, area: Rect, buf: *Buffer) void;
};

pub const TickerQuote = struct {
    symbol: []const u8,
    price: f64,
    change_pct: f64 = 0,
    history: []const f64 = &.{},
};
```
