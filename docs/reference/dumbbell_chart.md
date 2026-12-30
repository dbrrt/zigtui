# DumbbellChart

`DumbbellChart`: two values for each thing and the distance between them,
on one scale.

![DumbbellChart](../screenshots/dumbbell_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDumbbellChart(s: *Stage) !void {
    try s.widget(zui.charts.DumbbellChart{
        .a_name = "minutes at noon",
        .b_name = "in the evening",
        .items = &.{
            .{ .label = "first drink", .a = 3, .b = 7 },
            .{ .label = "ramen", .a = 11, .b = 24 },
            .{ .label = "soup", .a = 9, .b = 8 },
            .{ .label = "dessert", .a = 14, .b = 14 },
            .{ .label = "the bill", .a = 4, .b = 18 },
        },
    });
}
```

## Reference

From [`src/widget/dumbbell_chart.zig`](../../src/widget/dumbbell_chart.zig).

```zig
pub const DumbbellChart = struct {
    items: []const Dumbbell = &.{},
    /// What the two values are.
    a_name: []const u8 = "",
    b_name: []const u8 = "",
    style: Style = .{},
    a_style: Style = Style.default.withFg(.blue),
    b_style: Style = Style.default.withFg(.yellow),
    line_style: Style = Style.default.withDim(),

    pub fn render(self: DumbbellChart, area: Rect, buf: *Buffer) void;
};

pub const Dumbbell = struct {
    label: []const u8 = "",
    a: f64 = 0,
    b: f64 = 0,
};
```
