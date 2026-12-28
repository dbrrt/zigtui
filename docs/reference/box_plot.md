# BoxPlot

`BoxPlot`: the median, the middle half and the outliers of each group.

![BoxPlot](../screenshots/box_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBoxPlot(s: *Stage) !void {
    const ramen = try s.keep([_]f64{ 8, 9, 10, 11, 12, 12, 13, 14, 16, 24 });
    const tacos = try s.keep([_]f64{ 4, 5, 6, 7, 7, 8, 9, 12 });
    try s.widget(zui.BoxPlot{ .groups = &.{ .of("Ramen", ramen), .of("Tacos", tacos) }, .axis = .{ .title = "min" } });
}
```

## Reference

From [`src/widget/box_plot.zig`](../../src/widget/box_plot.zig).

```zig
pub const BoxPlot = struct {
    groups: []const BoxGroup,
    /// Defaults to everything there is to show.
    bounds: ?[2]f64 = null,
    axis: ?Axis = .{},
    symbol: []const u8 = "•",
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},

    /// Boxes of 3 rows, or bars of one row when those do not fit.
    pub fn render(self: BoxPlot, area: Rect, buf: *Buffer) void;
};

pub const BoxGroup = struct {
    name: []const u8 = "",
    /// Ends of the whiskers.
    low: f64,
    high: f64,
    /// Ends of the box, with half of the values between them.
    q1: f64,
    q3: f64,
    median: f64,
    /// Values drawn as points. Those between the whiskers are left out, so
    /// this can be all of them.
    values: []const f64 = &.{},
    style: Style = .{},

    /// Works out a group. It sorts `values` in place, and the group keeps
    /// pointing at them. A whisker ends at the last value within one and a
    /// half times the width of the box.
    pub fn of(name: []const u8, values: []f64) BoxGroup;
};
```
