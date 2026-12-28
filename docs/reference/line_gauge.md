# LineGauge

`LineGauge`: single-row progress, thinner than `Gauge`.

![LineGauge](../screenshots/line_gauge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLineGauge(s: *Stage) !void {
    try s.widget(zui.LineGauge{
        .ratio = 0.68,
        .show_percentage = true,
        .filled_style = Style.default.withFg(.green),
    });
}
```

## Reference

From [`src/widget/line_gauge.zig`](../../src/widget/line_gauge.zig).

```zig
pub const LineGauge = struct {
    /// Progress in [0, 1]; values outside are clamped.
    ratio: f32,
    /// Rendered before the line, followed by a space.
    label: []const u8 = "",
    filled_symbol: []const u8 = "━",
    unfilled_symbol: []const u8 = "─",
    style: Style = .{},
    filled_style: Style = .{},
    unfilled_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    /// Append a percentage after the line.
    show_percentage: bool = false,
    /// Styles for the filled part from a ratio on, in rising order.
    thresholds: []const gauge.Threshold = &.{},
    /// See `Gauge.indeterminate`.
    indeterminate: ?usize = null,

    pub fn render(self: LineGauge, area: Rect, buf: *Buffer) void;
};
```
