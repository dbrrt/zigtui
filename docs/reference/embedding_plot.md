# EmbeddingPlot

`EmbeddingPlot`: two-dimensional vector-embedding cluster scatter paired
with a pinned query marker (`✕`) and ranked nearest-neighbor sidebar.

![EmbeddingPlot](../screenshots/embedding_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEmbeddingPlot(s: *Stage) !void {
    try s.widget(zui.ai.EmbeddingPlot{
        .title = "Flavor Embeddings",
        .query_label = "Creamy Rice",
        .query_x = 0.72,
        .query_y = 0.62,
        .selected = 0,
        .points = &.{
            .{ .label = "Risotto", .x = 0.82, .y = 0.70, .cluster = 0 },
            .{ .label = "Paella", .x = 0.54, .y = 0.44, .cluster = 0 },
            .{ .label = "Congee", .x = 0.64, .y = 0.78, .cluster = 0 },
            .{ .label = "Ramen", .x = -0.52, .y = 0.36, .cluster = 1 },
            .{ .label = "Pho", .x = -0.66, .y = 0.22, .cluster = 1 },
            .{ .label = "Sorbet", .x = -0.35, .y = -0.74, .cluster = 2 },
        },
    });
}
```

## Reference

From [`src/widget/embedding_plot.zig`](../../src/widget/embedding_plot.zig).

```zig
pub const EmbeddingPlot = struct {
    title: []const u8 = "Embedding Plot",
    query_label: []const u8 = "Query",
    query_x: f64 = 0,
    query_y: f64 = 0,
    points: []const EmbeddingPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No embeddings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    axis_style: Style = Style.default.withDim(),
    query_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    cluster_a_info_style: Style = Style.default.withFg(.cyan),
    cluster_b_success_style: Style = Style.default.withFg(.green),
    cluster_c_warning_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn distanceToQuery(self: EmbeddingPlot, pt: EmbeddingPoint) f64;

    pub fn nearestOrder(self: EmbeddingPlot, out: []usize) usize;

    pub fn handleKey(self: *EmbeddingPlot, key: Key) bool;

    pub fn handleMouse(self: *EmbeddingPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EmbeddingPlot, area: Rect, buf: *Buffer) void;
};

pub const EmbeddingPoint = struct {
    label: []const u8,
    x: f64,
    y: f64,
    cluster: u8 = 0,
};
```
