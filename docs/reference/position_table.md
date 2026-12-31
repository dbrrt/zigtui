# PositionTable

`PositionTable`: open holdings grid showing long/short quantity, average
cost vs mark price, unrealized P&L, and intraday percentage change.

![PositionTable](../screenshots/position_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPositionTable(s: *Stage) !void {
    try s.widget(zui.charts.PositionTable{
        .title = "Pantry Desk Holdings",
        .selected = 0,
        .positions = &.{
            .{ .symbol = "WHEAT", .quantity = 120, .avg_cost = 512, .mark_price = 531, .day_change_pct = 1.9 },
            .{ .symbol = "COCOA", .quantity = -45, .avg_cost = 99, .mark_price = 104, .day_change_pct = -2.2 },
            .{ .symbol = "OLIVE", .quantity = 90, .avg_cost = 63, .mark_price = 68.5, .day_change_pct = 1.4 },
            .{ .symbol = "COFFEE", .quantity = 160, .avg_cost = 214, .mark_price = 226, .day_change_pct = 2.6 },
        },
    });
}
```

## Reference

From [`src/widget/position_table.zig`](../../src/widget/position_table.zig).

```zig
pub const PositionTable = struct {
    title: []const u8 = "Open Positions",
    currency: []const u8 = "$",
    positions: []const PositionRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No open positions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    profit_success_style: Style = Style.default.withFg(.green).withBold(),
    loss_danger_style: Style = Style.default.withFg(.red).withBold(),
    long_info_style: Style = Style.default.withFg(.cyan),
    short_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unrealizedPnl(p: PositionRow) f64;

    pub fn totalUnrealizedPnl(self: PositionTable) f64;

    pub fn handleKey(self: *PositionTable, key: Key) bool;

    pub fn handleMouse(self: *PositionTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PositionTable, area: Rect, buf: *Buffer) void;
};

pub const PositionRow = struct {
    symbol: []const u8,
    quantity: f64,
    avg_cost: f64,
    mark_price: f64,
    day_change_pct: f64 = 0,
};
```
