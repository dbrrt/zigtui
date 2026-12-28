# DialGauge

`DialGauge`: a value on a half circle, with colors for its zones.

![DialGauge](../screenshots/dial_gauge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDialGauge(s: *Stage) !void {
    try s.widget(zui.DialGauge{ .value = 78, .unit = "%", .label = "Tables taken", .thresholds = &.{ .{ .from = 0, .style = Style.default.withFg(.green) }, .{ .from = 50, .style = Style.default.withFg(.yellow) }, .{ .from = 85, .style = Style.default.withFg(.red) } } });
}
```

## Reference

From [`src/widget/dial_gauge.zig`](../../src/widget/dial_gauge.zig).

```zig
pub const DialGauge = struct {
    value: f64,
    bounds: [2]f64 = .{ 0, 100 },
    /// Styles from a value on, in rising order.
    thresholds: []const gauge.Threshold = &.{},
    /// Written after the value.
    unit: []const u8 = "",
    /// Under the arc, between the two ends of the range.
    label: []const u8 = "",
    filled_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withFg(.bright_black),
    value_style: Style = Style.default.withBold(),
    label_style: Style = Style.default.withDim(),

    pub fn render(self: DialGauge, area: Rect, buf: *Buffer) void;
};
```
