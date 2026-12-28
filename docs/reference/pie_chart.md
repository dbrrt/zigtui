# PieChart

`PieChart`: shares of a whole, as a pie or a ring.

![PieChart](../screenshots/pie_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPieChart(s: *Stage) !void {
    try s.widget(zui.PieChart{ .slices = &.{ .{ .label = "Ramen", .value = 45 }, .{ .label = "Tacos", .value = 30 }, .{ .label = "Pasta", .value = 17 }, .{ .label = "Tea", .value = 8 } }, .hole = 0.5 });
}
```

## Reference

From [`src/widget/pie_chart.zig`](../../src/widget/pie_chart.zig).

```zig
pub const PieChart = struct {
    slices: []const PieSlice,
    /// Size of the hole, from 0 for a pie to almost 1 for a thin ring.
    hole: f64 = 0,
    /// Written into the hole.
    label: []const u8 = "",
    /// Labels and shares, to the right.
    legend: bool = true,
    label_style: Style = Style.default.withBold(),
    legend_style: Style = .{},

    pub fn render(self: PieChart, area: Rect, buf: *Buffer) void;
};

pub const PieSlice = struct {
    label: []const u8 = "",
    /// Negative values count as 0.
    value: f64,
    style: Style = .{},
};
```
