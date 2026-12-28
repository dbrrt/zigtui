# AreaChart

`AreaChart`: series filled down to zero, one before the other or stacked.

![AreaChart](../screenshots/area_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAreaChart(s: *Stage) !void {
    try s.widget(zui.AreaChart{
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 4, 7, 5, 9, 12, 8, 10 } }, .{ .name = "Tacos", .values = &.{ 3, 4, 6, 5, 4, 7, 6 } }, .{ .name = "Tea", .values = &.{ 1, 2, 2, 4, 3, 3, 1 } } },
        .stacked = true,
        .y_bounds = .{ 0, 25 },
        .x_axis = .{ .labels = &.{ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" } },
        .y_axis = .{},
        .legend = true,
    });
}
```

## Reference

From [`src/widget/area_chart.zig`](../../src/widget/area_chart.zig).

```zig
pub const AreaChart = struct {
    /// The `values` of each one are drawn, from back to front or from the
    /// bottom up. Negative values count as 0.
    datasets: []const Dataset,
    stacked: bool = false,
    /// Defaults to 0 and the highest point.
    y_bounds: ?[2]f64 = null,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    legend: bool = false,

    pub fn render(self: AreaChart, area: Rect, buf: *Buffer) void;
};
```
