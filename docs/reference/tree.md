# Tree

`Tree`: a collapsible hierarchy rendered as an indented list.

![Tree](../screenshots/tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTree(s: *Stage) !void {
    const mains = try s.keep([_]zui.TreeNode{ .{ .label = "Ramen" }, .{ .label = "Pasta" }, .{ .label = "Tacos" } });
    const drinks = try s.keep([_]zui.TreeNode{ .{ .label = "Tea" }, .{ .label = "Wine" } });
    const roots = try s.keep([_]zui.TreeNode{
        .{ .label = "Mains", .expanded = true, .children = mains },
        .{ .label = "Drinks", .children = drinks },
    });
    try s.widget(zui.Tree{
        .roots = roots,
        .guides = true,
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
}
```

## Reference

From [`src/widget/tree.zig`](../../src/widget/tree.zig).

```zig
pub const Tree = struct {
    roots: []TreeNode,
    /// Index into the currently visible (flattened) rows.
    selected: usize = 0,
    offset: usize = 0,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    /// Columns added per level of depth.
    indent: u16 = 2,
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    leaf_symbol: []const u8 = "• ",
    loading_symbol: []const u8 = "⋯ ",
    /// Whether `handleKey` reacts.
    focused: bool = true,
    /// Draw lines from parents to children. Needs an `indent` of 2 or more.
    guides: bool = false,
    guide_style: Style = Style.default.withDim(),
    /// Rows Page Up and Page Down move by. `scrollToSelected` keeps it at
    /// the height of the tree.
    page: u16 = 10,
    /// A node that was expanded and has yet to load, see `takeRequest`.
    request: ?*TreeNode = null,

    /// Number of rows currently visible, i.e. counting the children of
    /// expanded nodes only.
    pub fn visibleCount(self: *const Tree) usize;

    /// The node at a visible row index, or null if out of range.
    pub fn nodeAt(self: *Tree, index: usize) ?*TreeNode;

    /// The currently selected node, if any.
    pub fn selectedNode(self: *Tree) ?*TreeNode;

    /// The row a node is on, or null while a parent is collapsed.
    pub fn indexOf(self: *const Tree, node: *const TreeNode) ?usize;

    /// Selects the first node with this `id`, expanding its parents.
    /// Returns whether there is one.
    pub fn selectId(self: *Tree, id: u32) bool;

    /// The parent of a node, or null for a root.
    pub fn parentOf(self: *Tree, node: *const TreeNode) ?*TreeNode;

    /// Opens or closes a node, keeping the selection on the same node. If
    /// that one disappears, its closed parent is selected.
    pub fn setExpanded(self: *Tree, node: *TreeNode, expanded: bool) void;

    /// The node that was just expanded for the first time, once. Load its
    /// children, set them, and set its `state` to `.ready`:
    ///
    /// ```zig
    /// if (self.tree.takeRequest()) |node| return .start(node, loadChildren);
    /// ```
    pub fn takeRequest(self: *Tree) ?*TreeNode;

    /// Expands or collapses the selected node. Leaves are unaffected.
    pub fn toggle(self: *Tree) void;

    pub fn expand(self: *Tree) void;

    pub fn collapse(self: *Tree) void;

    pub fn selectNext(self: *Tree) void;

    pub fn selectPrevious(self: *Tree) void;

    /// Up, Down, paging, Home and End move. Right opens a node, then goes to
    /// its first child. Left closes it, then goes to its parent. Enter and
    /// Space open or close. Returns whether the key was consumed.
    pub fn handleKey(self: *Tree, key: Key) bool;

    /// A left press selects the node under it, on its symbol also opens or
    /// closes it, and the wheel scrolls. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Tree, event: MouseEvent, area: Rect) bool;

    /// 0 for a root.
    pub fn depthOf(self: *Tree, node: *const TreeNode) u16;

    /// What is drawn before the name of a node.
    pub fn symbolOf(self: *const Tree, node: *const TreeNode) []const u8;

    pub fn scrollToSelected(self: *Tree, height: u16) void;

    pub fn render(self: Tree, area: Rect, buf: *Buffer) void;
};

/// A node in the hierarchy. `expanded` is mutable state, so the tree
/// borrows nodes mutably; keep them in your model.
pub const TreeNode = struct {
    label: []const u8,
    children: []TreeNode = &.{},
    expanded: bool = false,
    /// Free for callers to tag nodes with their own identifier.
    id: u32 = 0,
    /// `unloaded` children are fetched when the node is first expanded, see
    /// `Tree.takeRequest`.
    state: enum { ready, unloaded, loading } = .ready,

    pub fn isLeaf(self: TreeNode) bool;
};
```
