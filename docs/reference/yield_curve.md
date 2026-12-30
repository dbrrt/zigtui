# YieldCurve

`YieldCurve`: maturity-by-rate fixed-income term structure comparing
current, prior-month, and year-ago curves with curve-slope (`bps`) readout.

![YieldCurve](../screenshots/yield_curve.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawYieldCurve(s: *Stage) !void {
    try s.widget(zui.charts.YieldCurve{
        .title = "Agri Credit Term Curve",
        .tenors = &.{ "3M", "6M", "1Y", "2Y", "5Y", "10Y", "30Y" },
        .selected_curve = 0,
        .selected_tenor = 5,
        .curves = &.{
            .{ .name = "Now", .rates = &.{ 3.95, 4.05, 4.18, 4.35, 4.62, 4.88, 5.15 } },
            .{ .name = "-1M", .rates = &.{ 4.20, 4.22, 4.25, 4.32, 4.48, 4.68, 4.92 } },
            .{ .name = "-1Y", .rates = &.{ 5.15, 5.05, 4.85, 4.60, 4.38, 4.30, 4.42 } },
        },
    });
}
```

## Reference

From [`src/widget/yield_curve.zig`](../../src/widget/yield_curve.zig).

```zig
pub const YieldCurve = struct {
    title: []const u8 = "Yield Curve",
    tenors: []const []const u8 = &.{ "3M", "6M", "1Y", "2Y", "5Y", "10Y", "30Y" },
    curves: []const YieldSnapshot = &.{},
    selected_curve: usize = 0,
    selected_tenor: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No curve",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    prior_warning_style: Style = Style.default.withFg(.yellow),
    historical_muted_style: Style = Style.default.withDim(),
    inverted_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Long-minus-short term spread in basis points (`100 bps = 1.00%`).
    pub fn slopeBps(self: YieldCurve, curve_idx: usize) f64;

    pub fn handleKey(self: *YieldCurve, key: Key) bool;

    pub fn handleMouse(self: *YieldCurve, event: MouseEvent, area: Rect) bool;

    pub fn render(self: YieldCurve, area: Rect, buf: *Buffer) void;
};

pub const YieldSnapshot = struct {
    name: []const u8,
    /// Annualized percentage yields (`%`) across `tenors`.
    rates: []const f64,
};
```
