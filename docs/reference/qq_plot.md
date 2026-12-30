# QqPlot

`QqPlot`: quantile-quantile Braille scatter against a `y = x` reference
diagonal to inspect tail skew, normality, and quantile deviations.

![QqPlot](../screenshots/qq_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQqPlot(s: *Stage) !void {
    try s.widget(zui.charts.QqPlot{
        .title = "Wait Time Q-Q",
        .selected = 6,
        .points = &.{
            .{ .theoretical = -2.0, .sample = -1.8 },
            .{ .theoretical = -1.4, .sample = -1.3 },
            .{ .theoretical = -0.8, .sample = -0.8 },
            .{ .theoretical = -0.3, .sample = -0.2 },
            .{ .theoretical = 0.0, .sample = 0.1 },
            .{ .theoretical = 0.4, .sample = 0.4 },
            .{ .theoretical = 0.9, .sample = 1.1 },
            .{ .theoretical = 1.5, .sample = 2.0 },
            .{ .theoretical = 2.0, .sample = 2.9 },
        },
    });
}
```

## Reference

From [`src/widget/qq_plot.zig`](../../src/widget/qq_plot.zig).

```zig
pub const QqPlot = struct {
    title: []const u8 = "Q-Q Plot",
    points: []const QqPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_reference: bool = true,
    empty_text: []const u8 = "No quantiles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    point_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    outlier_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *QqPlot, key: Key) bool;

    pub fn handleMouse(self: *QqPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QqPlot, area: Rect, buf: *Buffer) void;
};

pub const QqPoint = struct {
    theoretical: f64,
    sample: f64,
};
```
