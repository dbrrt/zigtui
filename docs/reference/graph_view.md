# GraphView

`GraphView`: boxes with arrows between them, laid out in layers.

![GraphView](../screenshots/graph_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGraphView(s: *Stage) !void {
    try s.widget(zui.GraphView{
        .nodes = &.{ .{ .label = "order" }, .{ .label = "kitchen" }, .{ .label = "bar" }, .{ .label = "stock" }, .{ .label = "table" } },
        .edges = &.{ .{ .from = 0, .to = 1 }, .{ .from = 0, .to = 2 }, .{ .from = 0, .to = 3 }, .{ .from = 1, .to = 4 }, .{ .from = 2, .to = 4 } },
        .selected = 1,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/graph_view.zig`](../../src/widget/graph_view.zig).

```zig
pub const GraphView = struct {
    nodes: []const GraphNode,
    edges: []const GraphEdge,
    selected: usize = 0,
    /// Cells hidden at the left and at the top.
    offset_x: usize = 0,
    offset_y: usize = 0,
    focused: bool = false,
    border_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    line_style: Style = Style.default.withDim(),

    /// More than this are left out.
    pub const max_nodes = 64;

    pub const max_edges = 128;

    /// Up and Down follow an edge, and Left and Right go to the next node in
    /// the layer. Returns whether the key was consumed.
    pub fn handleKey(self: *GraphView, key: Key, area: Rect) bool;

    /// A left press selects, and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GraphView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GraphView, area: Rect, buf: *Buffer) void;
};

pub const GraphNode = struct { label: []const u8, style: Style = .{} };

/// Indexes of two nodes.
pub const GraphEdge = struct { from: usize, to: usize };
```
