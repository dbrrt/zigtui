# CandleScanner

`CandleScanner`: multi-timeframe trend and momentum signal grid (`1m`,
`15m`, `1h`, `4h`, `1D`) across watched symbols with confluence score.

![CandleScanner](../screenshots/candle_scanner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCandleScanner(s: *Stage) !void {
    try s.widget(zui.charts.CandleScanner{
        .title = "Agri Timeframe Scanner",
        .selected_row = 0,
        .selected_tf = 3,
        .symbols = &.{
            .{ .symbol = "WHEAT", .last_price = 531, .signals = &.{ .bull, .bull, .strong_bull, .strong_bull, .bull } },
            .{ .symbol = "COCOA", .last_price = 104, .signals = &.{ .bear, .neutral, .bull, .bull, .strong_bull } },
            .{ .symbol = "OLIVE", .last_price = 68.5, .signals = &.{ .neutral, .bull, .bull, .neutral, .bull } },
            .{ .symbol = "SUGAR", .last_price = 21.2, .signals = &.{ .bear, .strong_bear, .bear, .bear, .neutral } },
        },
    });
}
```

## Reference

From [`src/widget/candle_scanner.zig`](../../src/widget/candle_scanner.zig).

```zig
pub const CandleScanner = struct {
    title: []const u8 = "Candle Scanner",
    timeframes: []const []const u8 = &.{ "1m", "15m", "1h", "4h", "1D" },
    symbols: []const ScannedSymbol = &.{},
    selected_row: usize = 0,
    selected_tf: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bull_success_style: Style = Style.default.withFg(.green).withBold(),
    bear_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_muted_style: Style = Style.default.withDim(),
    confluence_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn confluenceScore(sym: ScannedSymbol) i32;

    pub fn handleKey(self: *CandleScanner, key: Key) bool;

    pub fn handleMouse(self: *CandleScanner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CandleScanner, area: Rect, buf: *Buffer) void;
};

pub const CandleSignal = enum {
    strong_bull,
    bull,
    neutral,
    bear,
    strong_bear,
};

pub const ScannedSymbol = struct {
    symbol: []const u8,
    last_price: f64,
    signals: []const CandleSignal = &.{},
};
```
