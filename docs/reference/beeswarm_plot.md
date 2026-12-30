# BeeswarmPlot

`BeeswarmPlot`: non-overlapping jittered strip of individual observations
per category around group median markers.

![BeeswarmPlot](../screenshots/beeswarm_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBeeswarmPlot(s: *Stage) !void {
    try s.widget(zui.charts.BeeswarmPlot{
        .title = "Turnaround (m)",
        .selected = 0,
        .groups = &.{
            .{ .label = "Ramen", .values = &.{ 5.2, 6.0, 6.1, 6.5, 6.8, 7.0, 7.2, 8.4, 9.1 } },
            .{ .label = "Grill", .values = &.{ 7.5, 8.2, 8.9, 9.0, 9.2, 10.1, 11.0, 12.4 } },
            .{ .label = "Gyoza", .values = &.{ 4.0, 4.5, 4.8, 4.9, 5.3, 5.8, 6.2 } },
        },
    });
}
```

## Reference

From [`src/widget/beeswarm_plot.zig`](../../src/widget/beeswarm_plot.zig).

```zig
pub const BeeswarmPlot = struct {
    title: []const u8 = "Beeswarm",
    groups: []const BeeswarmGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No observations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dot_accent_style: Style = Style.default.withFg(.cyan),
    dense_info_style: Style = Style.default.withFg(.green).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *BeeswarmPlot, key: Key) bool;

    pub fn handleMouse(self: *BeeswarmPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BeeswarmPlot, area: Rect, buf: *Buffer) void;
};

pub const BeeswarmGroup = struct {
    label: []const u8,
    values: []const f64,
};
```
