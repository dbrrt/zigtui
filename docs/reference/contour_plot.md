# ContourPlot

`ContourPlot`: 2D scalar field rendered with quantized elevation bands,
isoline ridge markers, and a 2D cursor readout.

![ContourPlot](../screenshots/contour_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContourPlot(s: *Stage) !void {
    try s.widget(zui.charts.ContourPlot{
        .title = "Deck Oven (°C)",
        .cols = 8,
        .levels = 5,
        .cursor_col = 4,
        .cursor_row = 2,
        .values = &.{
            185, 195, 210, 225, 228, 215, 198, 188,
            195, 218, 240, 258, 262, 244, 220, 198,
            200, 228, 255, 275, 278, 258, 230, 202,
            196, 220, 242, 260, 262, 245, 222, 198,
            186, 198, 214, 226, 228, 215, 198, 186,
        },
    });
}
```

## Reference

From [`src/widget/contour_plot.zig`](../../src/widget/contour_plot.zig).

```zig
pub const ContourPlot = struct {
    title: []const u8 = "Contour",
    /// Row-major scalar samples (`row * cols + col`).
    values: []const f64 = &.{},
    cols: usize = 0,
    levels: u8 = 5,
    cursor_col: usize = 0,
    cursor_row: usize = 0,
    show_header: bool = true,
    show_isolines: bool = true,
    empty_text: []const u8 = "No grid data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    peak_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn gridCols(self: ContourPlot) usize;

    pub fn gridRows(self: ContourPlot) usize;

    pub fn handleKey(self: *ContourPlot, key: Key) bool;

    pub fn handleMouse(self: *ContourPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ContourPlot, area: Rect, buf: *Buffer) void;
};
```
