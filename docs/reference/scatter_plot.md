# ScatterPlot

`ScatterPlot`: points in groups, each with a mark of its own.

![ScatterPlot](../screenshots/scatter_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawScatterPlot(s: *Stage) !void {
    try s.widget(zui.ScatterPlot{
        .groups = &.{
            .{ .name = "Lunch", .points = &.{ .{ 8, 12 }, .{ 11, 10 }, .{ 13, 15 }, .{ 15, 14 }, .{ 18, 19 }, .{ 20, 17 } } },
            .{ .name = "Dinner", .points = &.{ .{ 14, 26 }, .{ 19, 31 }, .{ 24, 29 }, .{ 27, 36 }, .{ 32, 41 }, .{ 35, 38 } }, .symbol = "▲" },
        },
        .x_axis = .{ .bounds = .{ 0, 50 }, .title = "min" },
        .y_axis = .{ .bounds = .{ 0, 50 } },
        .legend = true,
    });
}
```

## Reference

From [`src/widget/scatter_plot.zig`](../../src/widget/scatter_plot.zig).

```zig
pub const ScatterPlot = struct {
    groups: []const ScatterGroup,
    /// Ranges, if they should not be those of the points.
    x_bounds: ?[2]f64 = null,
    y_bounds: ?[2]f64 = null,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    legend: bool = false,

    pub fn render(self: ScatterPlot, area: Rect, buf: *Buffer) void;
};

pub const ScatterGroup = struct {
    name: []const u8 = "",
    points: []const [2]f64,
    /// Drawn at each point. Empty for a braille dot, which is finer but looks
    /// the same in every group.
    symbol: []const u8 = "●",
    style: Style = .{},
};
```
