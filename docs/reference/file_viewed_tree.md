# FileViewedTree

`FileViewedTree`: PR changed-files tree with `viewed` checkboxes,
since-last-review dirty badges, and `+add/-del` diff-line bars.

![FileViewedTree](../screenshots/file_viewed_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFileViewedTree(s: *Stage) !void {
    try s.widget(zui.git.FileViewedTree{
        .title = "PR Changed Files",
        .files = &.{
            .{ .path = "src/demi_glace.zig", .viewed = true, .added = 24, .deleted = 5 },
            .{ .path = "src/hollandaise.zig", .viewed = true, .dirty_since_review = true, .added = 14, .deleted = 3 },
            .{ .path = "src/plating_grid.zig", .viewed = false, .added = 41, .deleted = 0 },
            .{ .path = "tests/brix_test.zig", .viewed = true, .added = 18, .deleted = 2 },
        },
    });
}
```

## Reference

From [`src/widget/file_viewed_tree.zig`](../../src/widget/file_viewed_tree.zig).

```zig
pub const FileViewedTree = struct {
    title: []const u8 = "PR Changed Files",
    files: []const ViewedFileNode = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_diff_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No changed files in PR",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    viewed_success_style: Style = Style.default.withFg(.green).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    add_info_style: Style = Style.default.withFg(.green),
    del_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn viewedCount(self: FileViewedTree) usize;

    pub fn dirtyCount(self: FileViewedTree) usize;

    pub fn takeToggle(self: *FileViewedTree) ?usize;

    pub fn handleKey(self: *FileViewedTree, key: Key) bool;

    pub fn handleMouse(self: *FileViewedTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FileViewedTree, area: Rect, buf: *Buffer) void;
};

pub const ViewedFileNode = struct {
    path: []const u8,
    viewed: bool = false,
    dirty_since_review: bool = false,
    added: u16 = 0,
    deleted: u16 = 0,
};
```
