# Chart

`Canvas` and `Chart`: sub-cell plotting with braille characters.

Each terminal cell holds a 2×4 grid of braille dots, so a canvas has
eight times the resolution of the cells it covers. Dots accumulate
directly into the buffer — the existing braille glyph in a cell is
decoded, the new dot is OR'd in, and the result written back — so
plotting needs no scratch allocation.

![Chart](../screenshots/chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChart(s: *Stage) !void {
    const lunch = try s.once(@as([48]f64, undefined));
    const dinner = try s.once(@as([48]f64, undefined));
    for (lunch, dinner, 0..) |*a, *b, i| {
        const t = @as(f64, @floatFromInt(i)) * 0.14;
        a.* = 30 + 22 * @sin(t) + 6 * @sin(t * 2.7);
        b.* = 34 - 20 * @cos(t * 0.8);
    }
    try s.widget(zui.Chart{
        .datasets = &.{
            .{ .name = "lunch", .values = lunch, .style = Style.default.withFg(.cyan) },
            .{ .name = "dinner", .values = dinner, .style = Style.default.withFg(.yellow) },
        },
        .x_axis = .{ .labels = &.{ "Mon", "Wed", "Fri", "Sun" } },
        .y_axis = .{ .bounds = .{ 0, 80 } },
        .legend = true,
    });
}
```

## Reference

From [`src/widget/canvas.zig`](../../src/widget/canvas.zig).

```zig
/// A braille plot of one or more series, with optional axes and legend.
/// Wrap it in a `Block` if you want a frame or a title.
pub const Chart = struct {
    /// A single series, sampled evenly across the width.
    series: []const f64 = &.{},
    /// Several series, drawn in order. Used instead of `series`.
    datasets: []const Dataset = &.{},
    /// Vertical range. Defaults to the series' own min and max, padded
    /// so a flat series still renders.
    y_bounds: ?[2]f64 = null,
    style: Style = .{},
    mode: Dataset.Mode = .line,
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    /// Names of the datasets, over the top right of the plot.
    legend: bool = false,

    pub fn render(self: Chart, area: Rect, buf: *Buffer) void;

    /// Draws only the axes, for a plot of your own, and returns the area
    /// inside of them.
    pub fn renderAxes(self: Chart, area: Rect, x_bounds: [2]f64, y_bounds: [2]f64, buf: *Buffer) Rect;
};

/// One series of a `Chart`.
pub const Dataset = struct {
    name: []const u8 = "",
    /// Values an equal distance apart, at x = 0, 1, 2 and so on.
    values: []const f64 = &.{},
    /// Pairs of x and y, used instead of `values`.
    points: []const [2]f64 = &.{},
    style: Style = .{},
    mode: Mode = .line,

    pub const Mode = enum { line, points };
};

pub const Axis = struct {
    title: []const u8 = "",
    /// Defaults to the range of the data.
    bounds: ?[2]f64 = null,
    /// About this many labels, at round values.
    ticks: u16 = 5,
    /// Labels spread evenly along the axis, used instead of numbers.
    labels: []const []const u8 = &.{},
};

/// Colors for the parts of a chart that have none of their own.
pub const series_colors = [_]style_mod.Color{ .blue, .green, .yellow, .magenta, .cyan, .red };

/// The style of a part, with a color by its index if it has none.
pub fn seriesStyle(style: Style, index: usize) Style;

/// Where `value` is between two bounds, from 0 to 1.
pub fn position(value: f64, bounds: [2]f64) f64;

/// The range from the smallest to the largest value, made wide enough to
/// project onto. Without any value `lo` is above `hi`.
pub fn usableRange(lo: f64, hi: f64) [2]f64;

/// Names at the top right of a plot. The items have a `name`, a `style` and
/// maybe a `symbol`.
pub fn drawLegend(items: anytype, plot: Rect, style: Style, buf: *Buffer) void;
```
