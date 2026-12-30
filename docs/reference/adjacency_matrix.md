# AdjacencyMatrix

`AdjacencyMatrix`: seriated node-by-node directed connectivity grid shaded
by edge weight with 2D keyboard and mouse cursor inspection.

![AdjacencyMatrix](../screenshots/adjacency_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAdjacencyMatrix(s: *Stage) !void {
    try s.widget(zui.charts.AdjacencyMatrix{
        .title = "Flavor Affinity",
        .selected_row = 2,
        .selected_col = 0,
        .nodes = &.{ "Soy", "Miso", "Dashi", "Yuzu", "Mirin" },
        .weights = &.{
            0,  16, 28, 12, 22,
            14, 0,  31, 8,  19,
            26, 29, 0,  18, 24,
            10, 7,  17, 0,  11,
            21, 18, 25, 13, 0,
        },
    });
}
```

## Reference

From [`src/widget/adjacency_matrix.zig`](../../src/widget/adjacency_matrix.zig).

```zig
pub const AdjacencyMatrix = struct {
    title: []const u8 = "Adjacency",
    nodes: []const []const u8 = &.{},
    /// Row-major `N × N` edge weights (`weights[src * nodes.len + dst]`).
    weights: []const f64 = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    peak_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn weightAt(self: AdjacencyMatrix, r: usize, c: usize) f64;

    pub fn handleKey(self: *AdjacencyMatrix, key: Key) bool;

    pub fn handleMouse(self: *AdjacencyMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AdjacencyMatrix, area: Rect, buf: *Buffer) void;
};
```
