# TreeTable

`TreeTable`: a tree with more columns next to the names.

![TreeTable](../screenshots/tree_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTreeTable(s: *Stage) !void {
    const Sizes = struct {
        fn cellAt(_: *const anyopaque, node: *const zui.TreeNode, column: usize, scratch: []u8) zui.Content {
            if (column == 2) return .{ .text = if (node.children.len > 0) "folder" else "file" };
            return .{ .text = zui.format.size(node.id, scratch) };
        }
    };
    const widgets = try s.keep([_]zui.TreeNode{ .{ .label = "list.zig", .id = 18_000 }, .{ .label = "table.zig", .id = 34_000 } });
    const files = try s.keep([_]zui.TreeNode{ .{ .label = "widget", .children = widgets, .expanded = true, .id = 52_000 }, .{ .label = "root.zig", .id = 6_100 } });
    const roots = try s.keep([_]zui.TreeNode{.{ .label = "src", .children = files, .expanded = true, .id = 58_100 }});
    try s.widget(zui.TreeTable{
        .tree = .{ .roots = roots, .selected = 2 },
        .columns = &.{ .{ .title = "Name" }, .{ .title = "Size", .width = .{ .length = 8 }, .alignment = .right }, .{ .title = "Kind", .width = .{ .length = 6 } } },
        .context = roots,
        .cellAt = Sizes.cellAt,
    });
}
```

## Reference

From [`src/widget/tree_table.zig`](../../src/widget/tree_table.zig).

```zig
pub const TreeTable = struct {
    /// Holds the nodes, the selection and the symbols. Use its methods to
    /// open, close and find nodes.
    tree: Tree,
    /// The first one is for the tree.
    columns: []const TableColumn,
    context: *const anyopaque,
    /// The content of the columns after the first. Tell nodes apart by their
    /// `id`. Text can be formatted into `scratch`.
    cellAt: *const fn (context: *const anyopaque, node: *const TreeNode, column: usize, scratch: []u8) Content,
    focused: bool = true,
    header_style: Style = Style.default.withBold(),
    column_spacing: u16 = 1,

    /// As in `Tree`. Returns whether the key was consumed. `area` is the one
    /// passed to `render`.
    pub fn handleKey(self: *TreeTable, key: Key, area: Rect) bool;

    /// As in `Tree`. Returns whether the event was consumed.
    pub fn handleMouse(self: *TreeTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TreeTable, area: Rect, buf: *Buffer) void;
};
```
