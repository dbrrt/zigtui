# RadarChart

`RadarChart`: several measures of the same things, each on an axis of its
own around a center.

![RadarChart](../screenshots/radar_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRadarChart(s: *Stage) !void {
    try s.widget(zui.RadarChart{
        .axes = &.{ .{ .label = "Taste", .max = 5 }, .{ .label = "Price", .max = 5 }, .{ .label = "Speed", .max = 5 }, .{ .label = "Size", .max = 5 }, .{ .label = "Spice", .max = 5 } },
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 5, 2, 3, 4, 3 } }, .{ .name = "Tacos", .values = &.{ 3.5, 4, 5, 2, 4.5 } } },
        .legend = true,
    });
}
```

## Reference

From [`src/widget/radar_chart.zig`](../../src/widget/radar_chart.zig).

```zig
pub const RadarChart = struct {
    /// At least 3.
    axes: []const RadarAxis,
    /// One of the `values` per axis.
    datasets: []const Dataset,
    /// Lines around the center.
    rings: u8 = 2,
    legend: bool = false,
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},

    pub fn render(self: RadarChart, area: Rect, buf: *Buffer) void;
};

pub const RadarAxis = struct {
    label: []const u8 = "",
    /// The value at the outer end. The center is 0.
    max: f64 = 1,
};
```
