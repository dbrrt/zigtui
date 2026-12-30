# DotPlot

`DotPlot`: multi-series Cleveland dot plot comparing several series markers
per category along a shared horizontal scale.

![DotPlot](../screenshots/dot_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDotPlot(s: *Stage) !void {
    try s.widget(zui.charts.DotPlot{
        .series = &.{ "lunch", "dinner", "late" },
        .groups = &.{
            .{ .label = "ramen", .values = &.{ 45, 96, 72 } },
            .{ .label = "gyoza", .values = &.{ 28, 84, 64 } },
            .{ .label = "curry", .values = &.{ 62, 54, 18 } },
            .{ .label = "mochi", .values = &.{ 15, 48, 30 } },
        },
    });
}
```

## Reference

From [`src/widget/dot_plot.zig`](../../src/widget/dot_plot.zig).

```zig
pub const DotPlot = struct {
    groups: []const DotGroup = &.{},
    series: []const []const u8 = &.{},
    show_range: bool = true,
    show_legend: bool = true,
    style: Style = .{},
    a_style: Style = Style.default.withFg(.cyan).withBold(),
    b_style: Style = Style.default.withFg(.yellow).withBold(),
    c_style: Style = Style.default.withFg(.magenta).withBold(),
    d_style: Style = Style.default.withFg(.green).withBold(),
    range_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),

    pub fn render(self: DotPlot, area: Rect, buf: *Buffer) void;
};

pub const DotGroup = struct {
    label: []const u8 = "",
    values: []const f64 = &.{},
};
```
