# FileHistoryList

`FileHistoryList`: single-file revision timeline across renames showing
commit hash, author, line delta bar, and inline summary.

![FileHistoryList](../screenshots/file_history_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFileHistoryList(s: *Stage) !void {
    try s.widget(zui.git.FileHistoryList{
        .file_path = "src/demi_glace.zig",
        .revisions = &.{
            .{ .sha = "a18c4f2", .author = "auguste", .subject = "Simmer marrow 12h", .added = 28, .deleted = 6 },
            .{ .sha = "74b9e10", .author = "marie", .subject = "Clarify veal stock", .added = 94, .deleted = 12, .renamed_from = "stock.zig" },
            .{ .sha = "3e09d4a", .author = "ferran", .subject = "Skim gelatin raft", .added = 19, .deleted = 8 },
            .{ .sha = "19f7b02", .author = "rene", .subject = "Roast mirepoix base", .added = 62, .deleted = 0 },
        },
    });
}
```

## Reference

From [`src/widget/file_history_list.zig`](../../src/widget/file_history_list.zig).

```zig
pub const FileHistoryList = struct {
    file_path: []const u8 = "file.zig",
    revisions: []const FileRevisionEntry = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_renames: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No file history",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sha_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    author_info_style: Style = Style.default.withFg(.cyan),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    del_danger_style: Style = Style.default.withFg(.red).withBold(),
    rename_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn renameCount(self: FileHistoryList) usize;

    pub fn takeDiff(self: *FileHistoryList) ?usize;

    pub fn handleKey(self: *FileHistoryList, key: Key) bool;

    pub fn handleMouse(self: *FileHistoryList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FileHistoryList, area: Rect, buf: *Buffer) void;
};

pub const FileRevisionEntry = struct {
    sha: []const u8,
    author: []const u8,
    subject: []const u8,
    added: u16 = 0,
    deleted: u16 = 0,
    renamed_from: []const u8 = "",
};
```
