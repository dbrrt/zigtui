# PointFigureChart

`PointFigureChart`: classic `X` (rising) and `O` (falling) reversal columns
condensing multi-week price swings into support and resistance breakouts.

![PointFigureChart](../screenshots/point_figure_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPointFigureChart(s: *Stage) !void {
    try s.widget(zui.charts.PointFigureChart{
        .title = "Olive Oil 3-Box P&F",
        .box_size = 1.0,
        .reversal_boxes = 3,
        .selected = 4,
        .prices = &.{ 60, 62, 65, 67, 63, 61, 64, 68, 70, 66, 63, 67, 71, 73, 69, 66, 70, 74 },
    });
}
```

## Reference

From [`src/widget/point_figure_chart.zig`](../../src/widget/point_figure_chart.zig).

```zig
pub const PointFigureChart = struct {
    title: []const u8 = "Point & Figure",
    prices: []const f64 = &.{},
    box_size: f64 = 1.0,
    reversal_boxes: usize = 3,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No columns",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    x_success_style: Style = Style.default.withFg(.green).withBold(),
    o_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn buildColumns(self: PointFigureChart, out: *[max_cols]PnfColumn) usize;

    pub fn handleKey(self: *PointFigureChart, key: Key) bool;

    pub fn handleMouse(self: *PointFigureChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PointFigureChart, area: Rect, buf: *Buffer) void;
};

pub const PnfColumn = struct {
    low_box: i32,
    high_box: i32,
    rising: bool,
};
```
