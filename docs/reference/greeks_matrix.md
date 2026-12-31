# GreeksMatrix

`GreeksMatrix`: portfolio option-exposure grid aggregating `Delta`, `Gamma`,
`Vega`, and `Theta` across underlyings and expiries with net book totals.

![GreeksMatrix](../screenshots/greeks_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGreeksMatrix(s: *Stage) !void {
    try s.widget(zui.charts.GreeksMatrix{
        .title = "Harvest Options Greeks",
        .selected_row = 0,
        .selected_greek = 0,
        .exposures = &.{
            .{ .underlying = "WHT", .expiry = "30D", .delta = 92, .gamma = 4.6, .vega = 135, .theta = -26 },
            .{ .underlying = "CRN", .expiry = "60D", .delta = -38, .gamma = 2.1, .vega = 82, .theta = -17 },
            .{ .underlying = "CCK", .expiry = "45D", .delta = 54, .gamma = -2.4, .vega = -48, .theta = 14 },
            .{ .underlying = "COF", .expiry = "90D", .delta = 31, .gamma = 1.5, .vega = 96, .theta = -12 },
        },
    });
}
```

## Reference

From [`src/widget/greeks_matrix.zig`](../../src/widget/greeks_matrix.zig).

```zig
pub const GreeksMatrix = struct {
    title: []const u8 = "Greeks Matrix",
    exposures: []const GreekExposure = &.{},
    selected_row: usize = 0,
    selected_greek: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No exposures",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pos_success_style: Style = Style.default.withFg(.green),
    neg_danger_style: Style = Style.default.withFg(.red),
    neutral_muted_style: Style = Style.default.withDim(),
    total_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totals(self: GreeksMatrix) GreekExposure;

    pub fn handleKey(self: *GreeksMatrix, key: Key) bool;

    pub fn handleMouse(self: *GreeksMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GreeksMatrix, area: Rect, buf: *Buffer) void;
};

pub const GreekExposure = struct {
    underlying: []const u8,
    expiry: []const u8 = "",
    delta: f64 = 0,
    gamma: f64 = 0,
    vega: f64 = 0,
    theta: f64 = 0,
};
```
