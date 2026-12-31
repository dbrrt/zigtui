# SparseCheckoutTree

`SparseCheckoutTree`: repository directory tree with cone-mode inclusion
toggles and on-disk working-tree size estimate.

![SparseCheckoutTree](../screenshots/sparse_checkout_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSparseCheckoutTree(s: *Stage) !void {
    try s.widget(zui.git.SparseCheckoutTree{
        .title = "Sparse Checkout",
        .cone_mode = true,
        .dirs = &.{
            .{ .path = "pkgs/pantry-core/", .depth = 0, .included = true, .size_mb = 18 },
            .{ .path = "apps/bistro-tui/", .depth = 0, .included = true, .size_mb = 12 },
            .{ .path = "datasets/wine-archive/", .depth = 0, .included = false, .size_mb = 640 },
            .{ .path = "docs/historic-menus/", .depth = 0, .included = false, .size_mb = 215 },
        },
    });
}
```

## Reference

From [`src/widget/sparse_checkout_tree.zig`](../../src/widget/sparse_checkout_tree.zig).

```zig
pub const SparseCheckoutTree = struct {
    title: []const u8 = "Sparse Checkout",
    cone_mode: bool = true,
    dirs: []const SparseDirNode = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_sizes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No repository directories",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inc_success_style: Style = Style.default.withFg(.green).withBold(),
    exc_muted_style: Style = Style.default.withDim(),
    cone_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn includedSizeMb(self: SparseCheckoutTree) u64;

    pub fn includedCount(self: SparseCheckoutTree) usize;

    pub fn takeToggle(self: *SparseCheckoutTree) ?usize;

    pub fn handleKey(self: *SparseCheckoutTree, key: Key) bool;

    pub fn handleMouse(self: *SparseCheckoutTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SparseCheckoutTree, area: Rect, buf: *Buffer) void;
};

pub const SparseDirNode = struct {
    path: []const u8,
    depth: u8 = 0,
    included: bool = true,
    size_mb: u32 = 0,
};
```
