# ControlChart

`ControlChart`: statistical process control series with mean centerline,
upper and lower control limits, and out-of-bounds points flagged with `!`.

![ControlChart](../screenshots/control_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawControlChart(s: *Stage) !void {
    try s.widget(zui.charts.ControlChart{
        .title = "Broth °C",
        .mean = 90,
        .lcl = 86,
        .ucl = 94,
        .values = &.{
            90.2, 89.8, 90.5, 91.1, 89.4, 90.0, 95.8, 92.0,
            90.3, 89.7, 88.9, 90.1, 84.2, 88.5, 90.4, 90.0,
            91.2, 89.9, 90.6, 90.1, 89.5, 90.2, 90.8, 90.1,
        },
    });
}
```

## Reference

From [`src/widget/control_chart.zig`](../../src/widget/control_chart.zig).

```zig
pub const ControlChart = struct {
    values: []const f64 = &.{},
    mean: f64 = 0,
    ucl: f64 = 1,
    lcl: f64 = -1,
    title: []const u8 = "",
    show_summary: bool = true,
    show_limits: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    guide_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Count of finite sample points outside `[lcl, ucl]`.
    pub fn violations(self: ControlChart) usize;

    pub fn render(self: ControlChart, area: Rect, buf: *Buffer) void;
};
```
