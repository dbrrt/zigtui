# StemLeafPlot

`StemLeafPlot`: classic stem-and-leaf tabular distribution preserving exact
significant digits alongside cumulative stem counts.

![StemLeafPlot](../screenshots/stem_leaf_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStemLeafPlot(s: *Stage) !void {
    try s.widget(zui.charts.StemLeafPlot{
        .title = "Bake Temp (+200C)",
        .stem_unit = 10,
        .values = &.{ 12, 15, 18, 20, 22, 24, 24, 27, 31, 33, 35, 38, 40, 45 },
    });
}
```

## Reference

From [`src/widget/stem_leaf_plot.zig`](../../src/widget/stem_leaf_plot.zig).

```zig
pub const StemLeafPlot = struct {
    title: []const u8 = "Stem & Leaf",
    values: []const f64 = &.{},
    /// Unit represented by each stem (`10` means `2 | 4` = `24`).
    stem_unit: f64 = 10,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No values",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stem_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    leaf_info_style: Style = Style.default.withFg(.green),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *StemLeafPlot, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *StemLeafPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StemLeafPlot, area: Rect, buf: *Buffer) void;
};
```
