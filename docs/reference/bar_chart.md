# BarChart

`BarChart`: labeled bars, horizontal or vertical, with sub-cell
precision from the eighth-block characters.

![BarChart](../screenshots/bar_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBarChart(s: *Stage) !void {
    try s.widget(zui.BarChart{
        .bars = &.{
            .{ .label = "Ramen", .value = 42 },
            .{ .label = "Pasta", .value = 31 },
            .{ .label = "Tacos", .value = -17, .style = Style.default.withFg(.red) },
        },
        .show_axis = true,
        .bar_style = Style.default.withFg(.yellow),
        .bar_gap = 0,
    });
}
```

## Reference

From [`src/widget/barchart.zig`](../../src/widget/barchart.zig).

```zig
pub const BarChart = struct {
    bars: []const Bar,
    /// Value mapped to a full-length bar. Defaults to the largest bar.
    max: ?i64 = null,
    /// Value at the other end. Defaults to the smallest bar below zero.
    min: ?i64 = null,
    direction: enum { horizontal, vertical } = .horizontal,
    /// Draw parts next to each other or end to end.
    parts: enum { grouped, stacked } = .grouped,
    /// Thickness of each bar: columns when vertical, rows when horizontal.
    bar_width: u16 = 1,
    /// Blank cells between adjacent bars.
    bar_gap: u16 = 1,
    style: Style = .{},
    bar_style: Style = .{},
    label_style: Style = .{},
    value_style: Style = Style.default.withDim(),
    show_values: bool = true,
    /// Write the ends of the scale next to the bars.
    show_axis: bool = false,

    pub fn render(self: BarChart, area: Rect, buf: *Buffer) void;
};

pub const Bar = struct {
    label: []const u8 = "",
    value: i64 = 0,
    /// Overrides `BarChart.bar_style` for this bar.
    style: ?Style = null,
    /// Several values in one place, drawn as `BarChart.parts` says. Used
    /// instead of `value`.
    parts: []const BarPart = &.{},
};

pub const BarPart = struct { value: i64, style: Style = .{} };
```
