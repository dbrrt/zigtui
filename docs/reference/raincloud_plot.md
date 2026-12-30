# RaincloudPlot

`RaincloudPlot`: half-density eighth-block ridge paired with quartile box
whiskers and raw sample raindrops per category.

![RaincloudPlot](../screenshots/raincloud_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRaincloudPlot(s: *Stage) !void {
    try s.widget(zui.charts.RaincloudPlot{
        .title = "Noodle Boil (s)",
        .selected = 0,
        .groups = &.{
            .{
                .label = "Hakata",
                .min = 35,
                .q1 = 42,
                .median = 46,
                .q3 = 51,
                .max = 60,
                .density = &.{ 0.2, 0.7, 1.0, 0.8, 0.3 },
                .samples = &.{ 37, 42, 45, 46, 49, 52, 58 },
            },
            .{
                .label = "Sapporo",
                .min = 65,
                .q1 = 74,
                .median = 80,
                .q3 = 87,
                .max = 98,
                .density = &.{ 0.2, 0.5, 1.0, 0.7, 0.3 },
                .samples = &.{ 68, 74, 79, 81, 86, 94 },
            },
        },
    });
}
```

## Reference

From [`src/widget/raincloud_plot.zig`](../../src/widget/raincloud_plot.zig).

```zig
pub const RaincloudPlot = struct {
    title: []const u8 = "Raincloud",
    groups: []const RaincloudGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cloud_accent_style: Style = Style.default.withFg(.cyan),
    box_info_style: Style = Style.default.withFg(.green).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_marker_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *RaincloudPlot, key: Key) bool;

    pub fn handleMouse(self: *RaincloudPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RaincloudPlot, area: Rect, buf: *Buffer) void;
};

pub const RaincloudGroup = struct {
    label: []const u8,
    min: f64,
    q1: f64,
    median: f64,
    q3: f64,
    max: f64,
    density: []const f64 = &.{},
    samples: []const f64 = &.{},
};
```
