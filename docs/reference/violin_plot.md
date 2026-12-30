# ViolinPlot

`ViolinPlot`: mirrored kernel-density curves per group with median and
interquartile markers along a shared value axis.

![ViolinPlot](../screenshots/violin_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawViolinPlot(s: *Stage) !void {
    try s.widget(zui.charts.ViolinPlot{
        .title = "Ticket Time (min)",
        .groups = &.{
            .{ .label = "Ramen", .min = 4, .q1 = 6, .median = 7.5, .q3 = 9, .max = 12, .density = &.{ 0.2, 0.7, 1.0, 0.6, 0.2 } },
            .{ .label = "Grill", .min = 5, .q1 = 8, .median = 10, .q3 = 12, .max = 15, .density = &.{ 0.2, 0.5, 1.0, 0.8, 0.3 } },
            .{ .label = "Gyoza", .min = 3, .q1 = 5, .median = 6, .q3 = 7, .max = 9, .density = &.{ 0.3, 0.9, 1.0, 0.4, 0.1 } },
        },
    });
}
```

## Reference

From [`src/widget/violin_plot.zig`](../../src/widget/violin_plot.zig).

```zig
pub const ViolinPlot = struct {
    title: []const u8 = "Violin",
    groups: []const ViolinGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_axis: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    body_accent_style: Style = Style.default.withFg(.cyan),
    iqr_info_style: Style = Style.default.withFg(.cyan).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Left/Right moves between violin groups.
    pub fn handleKey(self: *ViolinPlot, key: Key) bool;

    pub fn handleMouse(self: *ViolinPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ViolinPlot, area: Rect, buf: *Buffer) void;
};

pub const ViolinGroup = struct {
    label: []const u8,
    min: f64 = 0,
    q1: f64,
    median: f64,
    q3: f64,
    max: f64 = 1,
    /// Relative density samples from `min` to `max`.
    density: []const f64 = &.{},
};
```
