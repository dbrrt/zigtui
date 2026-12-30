# EcdfPlot

`EcdfPlot`: empirical cumulative distribution step curves (`0.0..1.0`)
comparing sample percentiles across one or more series.

![EcdfPlot](../screenshots/ecdf_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEcdfPlot(s: *Stage) !void {
    try s.widget(zui.charts.EcdfPlot{
        .title = "Ticket Latency (m)",
        .percentile_pct = 80,
        .series = &.{
            .{ .name = "Counter", .values = &.{ 3.5, 4.2, 5.0, 5.5, 6.1, 7.0, 8.2, 9.5 } },
            .{ .name = "Patio", .values = &.{ 5.0, 6.2, 7.4, 8.5, 9.8, 11.2, 13.0, 15.5 } },
        },
    });
}
```

## Reference

From [`src/widget/ecdf_plot.zig`](../../src/widget/ecdf_plot.zig).

```zig
pub const EcdfPlot = struct {
    title: []const u8 = "ECDF",
    series: []const EcdfSeries = &.{},
    selected_series: usize = 0,
    /// Inspected percentile (`0..100`).
    percentile_pct: u8 = 50,
    show_header: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *EcdfPlot, key: Key) bool;

    pub fn handleMouse(self: *EcdfPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EcdfPlot, area: Rect, buf: *Buffer) void;
};

pub const EcdfSeries = struct {
    name: []const u8,
    /// Sample observations ordered from smallest to largest.
    values: []const f64,
};
```
