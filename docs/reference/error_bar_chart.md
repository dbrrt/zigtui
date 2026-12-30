# ErrorBarChart

`ErrorBarChart`: point estimates with asymmetric confidence intervals or
standard-deviation whiskers and an optional reference baseline.

![ErrorBarChart](../screenshots/error_bar_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawErrorBarChart(s: *Stage) !void {
    try s.widget(zui.charts.ErrorBarChart{
        .title = "Menu Lift (95% CI)",
        .baseline = 0,
        .items = &.{
            .{ .label = "Tasting", .estimate = 4.2, .low = 1.8, .high = 6.6 },
            .{ .label = "Omakase", .estimate = 2.6, .low = 0.5, .high = 4.7 },
            .{ .label = "Lunch", .estimate = 0.4, .low = -1.4, .high = 2.2 },
            .{ .label = "Late Bar", .estimate = -2.1, .low = -4.0, .high = -0.3 },
        },
    });
}
```

## Reference

From [`src/widget/error_bar_chart.zig`](../../src/widget/error_bar_chart.zig).

```zig
pub const ErrorBarChart = struct {
    title: []const u8 = "Error Bars",
    items: []const ErrorBarItem = &.{},
    baseline: ?f64 = null,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No estimates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    whisker_accent_style: Style = Style.default.withFg(.cyan),
    above_success_style: Style = Style.default.withFg(.green).withBold(),
    below_danger_style: Style = Style.default.withFg(.red).withBold(),
    point_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ErrorBarChart, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ErrorBarChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ErrorBarChart, area: Rect, buf: *Buffer) void;
};

pub const ErrorBarItem = struct {
    label: []const u8,
    estimate: f64,
    low: f64,
    high: f64,
};
```
