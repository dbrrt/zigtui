# TradeTape

`TradeTape`: time-and-sales execution stream coloring aggressor side,
proportional print size bars, and `[BLK]` institutional block-trade flags.

![TradeTape](../screenshots/trade_tape.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTradeTape(s: *Stage) !void {
    try s.widget(zui.charts.TradeTape{
        .title = "Cocoa Futures Tape",
        .block_threshold = 400,
        .selected = 1,
        .prints = &.{
            .{ .timestamp = "10:14:03", .symbol = "CCK", .price = 103.2, .size = 140, .side = .buy },
            .{ .timestamp = "10:14:07", .symbol = "CCK", .price = 103.5, .size = 680, .side = .buy },
            .{ .timestamp = "10:14:11", .symbol = "CCK", .price = 103.4, .size = 220, .side = .sell },
            .{ .timestamp = "10:14:16", .symbol = "CCK", .price = 103.6, .size = 510, .side = .buy },
            .{ .timestamp = "10:14:20", .symbol = "CCK", .price = 103.3, .size = 95, .side = .cross },
        },
    });
}
```

## Reference

From [`src/widget/trade_tape.zig`](../../src/widget/trade_tape.zig).

```zig
pub const TradeTape = struct {
    title: []const u8 = "Trade Tape",
    block_threshold: f64 = 500,
    prints: []const TapePrint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No prints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    buy_success_style: Style = Style.default.withFg(.green),
    sell_danger_style: Style = Style.default.withFg(.red),
    cross_muted_style: Style = Style.default.withDim(),
    block_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isBlock(self: TradeTape, p: TapePrint) bool;

    pub fn netDeltaVolume(self: TradeTape) f64;

    pub fn handleKey(self: *TradeTape, key: Key) bool;

    pub fn handleMouse(self: *TradeTape, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TradeTape, area: Rect, buf: *Buffer) void;
};

pub const TradeSide = enum {
    buy,
    sell,
    cross,
};

pub const TapePrint = struct {
    timestamp: []const u8,
    symbol: []const u8 = "",
    price: f64,
    size: f64,
    side: TradeSide = .buy,
};
```
