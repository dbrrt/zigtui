# UndoTree

`UndoTree`: branching edit-history tree with revision numbers, timestamps,
saved-state badges, active head marker, and diff preview for the selected node.

![UndoTree](../screenshots/undo_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawUndoTree(s: *Stage) !void {
    try s.widget(zui.code.UndoTree{
        .title = "Undo Tree",
        .selected = 0,
        .nodes = &.{
            .{ .rev = 15, .branch_prefix = "●", .age = "12s", .active = true, .summary = "clamp butter temp to 62C", .diff_line = "+ const max_temp_c: f32 = 62.0;" },
            .{ .rev = 14, .branch_prefix = "├─○", .age = "2m", .saved = true, .summary = "save Hollandaise ratio", .diff_line = "+ const yolk_ratio: f32 = 0.28;" },
            .{ .rev = 13, .branch_prefix = "│ └─○", .age = "6m", .summary = "try tarragon reduction", .diff_line = "- const herb = .parsley;" },
            .{ .rev = 12, .branch_prefix = "○", .age = "14m", .saved = true, .summary = "initial emulsion kernel", .diff_line = "+ pub fn whisk() !Sauce {" },
        },
    });
}
```

## Reference

From [`src/widget/undo_tree.zig`](../../src/widget/undo_tree.zig).

```zig
pub const UndoTree = struct {
    title: []const u8 = "Undo Tree",
    nodes: []const UndoNode = &.{},
    selected: usize = 0,
    restore_requested: ?usize = null,
    show_diff: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No undo revisions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tree_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    saved_info_style: Style = Style.default.withFg(.cyan).withBold(),
    diff_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn savedCount(self: UndoTree) usize;

    pub fn takeRestore(self: *UndoTree) ?usize;

    pub fn handleKey(self: *UndoTree, key: Key) bool;

    pub fn handleMouse(self: *UndoTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: UndoTree, area: Rect, buf: *Buffer) void;
};

pub const UndoNode = struct {
    rev: u32,
    branch_prefix: []const u8 = "●",
    age: []const u8 = "",
    saved: bool = false,
    active: bool = false,
    summary: []const u8 = "",
    diff_line: []const u8 = "",
};
```
