# MarimekkoChart

`MarimekkoChart`: variable-width stacked columns where horizontal width
encodes category total and vertical segments encode sub-shares.

![MarimekkoChart](../screenshots/marimekko_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMarimekkoChart(s: *Stage) !void {
    try s.widget(zui.charts.MarimekkoChart{
        .series = &.{ "dine-in", "takeout", "delivery" },
        .columns = &.{
            .{ .label = "dinner", .segments = &.{ 54, 24, 22 } },
            .{ .label = "lunch", .segments = &.{ 28, 30, 12 } },
            .{ .label = "late", .segments = &.{ 10, 14, 16 } },
        },
    });
}
```

## Reference

From [`src/widget/marimekko_chart.zig`](../../src/widget/marimekko_chart.zig).

```zig
pub const MarimekkoChart = struct {
    columns: []const MekkoColumn = &.{},
    series: []const []const u8 = &.{},
    show_labels: bool = true,
    show_legend: bool = true,
    gap: u16 = 1,
    style: Style = .{},
    a_accent_style: Style = Style.default.withFg(.cyan),
    b_accent_style: Style = Style.default.withFg(.yellow),
    c_accent_style: Style = Style.default.withFg(.green),
    d_accent_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),

    pub const max_columns = 32;

    pub fn render(self: MarimekkoChart, area: Rect, buf: *Buffer) void;
};

pub const MekkoColumn = struct {
    label: []const u8 = "",
    segments: []const f64 = &.{},
};
```
