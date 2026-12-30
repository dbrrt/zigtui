# WaffleChart

`WaffleChart`: parts of a whole as squares, which are easier to compare
than the slices of a pie.

![WaffleChart](../screenshots/waffle_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWaffleChart(s: *Stage) !void {
    try s.widget(zui.charts.WaffleChart{
        .slices = &.{
            .{ .label = "ramen", .value = 41, .color = .red },
            .{ .label = "rice", .value = 23, .color = .yellow, .symbol = "◆" },
            .{ .label = "soup", .value = 19, .color = .green, .symbol = "●" },
            .{ .label = "tea", .value = 11, .color = .cyan, .symbol = "▲" },
            .{ .label = "other", .value = 6, .color = .magenta, .symbol = "○" },
        },
    });
}
```

## Reference

From [`src/widget/waffle_chart.zig`](../../src/widget/waffle_chart.zig).

```zig
pub const WaffleChart = struct {
    slices: []const WaffleSlice = &.{},
    columns: u16 = 10,
    show_legend: bool = true,
    style: Style = .{},
    empty_style: Style = Style.default.withDim(),

    pub fn render(self: WaffleChart, area: Rect, buf: *Buffer) void;
};

pub const WaffleSlice = struct {
    label: []const u8 = "",
    value: f64 = 0,
    color: Color = .blue,
    /// Tells the slices apart without colors.
    symbol: []const u8 = "■",
};
```
