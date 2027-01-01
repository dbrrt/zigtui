# FileExplorer

`FileExplorer`: collapsible workspace file tree with indentation guides,
git status badges, diagnostic indicators, active-file highlight, and
inline path filtering.

![FileExplorer](../screenshots/file_explorer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFileExplorer(s: *Stage) !void {
    try s.widget(zui.code.FileExplorer{
        .title = "WORKSPACE",
        .selected = 2,
        .active_index = 2,
        .entries = &.{
            .{ .name = "src", .path = "src", .depth = 0, .kind = .dir, .expanded = true },
            .{ .name = "widget", .path = "src/widget", .depth = 1, .kind = .dir, .expanded = true },
            .{ .name = "code_editor.zig", .path = "src/widget/code_editor.zig", .depth = 2, .kind = .file, .git_status = .modified, .dirty = true },
            .{ .name = "file_explorer.zig", .path = "src/widget/file_explorer.zig", .depth = 2, .kind = .file, .git_status = .added },
            .{ .name = "main.zig", .path = "src/main.zig", .depth = 1, .kind = .file, .errors = 1 },
            .{ .name = "docs", .path = "docs", .depth = 0, .kind = .dir, .expanded = false },
            .{ .name = "guide.md", .path = "docs/guide.md", .depth = 1, .kind = .file },
            .{ .name = "build.zig", .path = "build.zig", .depth = 0, .kind = .file, .git_status = .untracked },
        },
    });
}
```

## Reference

From [`src/widget/file_explorer.zig`](../../src/widget/file_explorer.zig).

```zig
pub const FileExplorer = struct {
    title: []const u8 = "EXPLORER",
    entries: []const ExplorerEntry = &.{},
    /// Selected row among currently visible entries.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `entries` for the currently active editor file.
    active_index: ?usize = null,
    filter: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    show_guides: bool = true,
    show_git_status: bool = true,
    show_diagnostics: bool = true,
    request: ?ExplorerRequest = null,
    empty_text: []const u8 = "No files in workspace",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dir_style: Style = Style.default.withFg(.blue).withBold(),
    file_style: Style = .{},
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    selected_style: Style = Style.default.withReverse(),
    guide_style: Style = Style.default.withDim(),
    git_modified_style: Style = Style.default.withFg(.yellow).withBold(),
    git_added_style: Style = Style.default.withFg(.green).withBold(),
    git_deleted_style: Style = Style.default.withFg(.red).withBold(),
    git_untracked_style: Style = Style.default.withFg(.green),
    git_conflict_style: Style = Style.default.withFg(.magenta).withBold(),
    ignored_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    filter_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending open/toggle/new/rename/delete request, once.
    pub fn takeRequest(self: *FileExplorer) ?ExplorerRequest;

    /// Number of visible rows after folding collapsed directories and filtering.
    pub fn visibleCount(self: *const FileExplorer) usize;

    /// Entry index at visible row `row`, or null if out of range.
    pub fn entryIndexAt(self: *const FileExplorer, row: usize) ?usize;

    /// Currently selected entry index into `entries`, if any.
    pub fn selectedEntryIndex(self: *const FileExplorer) ?usize;

    /// Entry index at `pos`, or null when `pos` is outside the visible rows.
    pub fn entryAt(self: *const FileExplorer, pos: geometry.Position, area: Rect) ?usize;

    pub fn gitStatusBadge(status: ExplorerGitStatus) []const u8;

    pub fn handleKey(self: *FileExplorer, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *FileExplorer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FileExplorer, area: Rect, buf: *Buffer) void;
};

pub const ExplorerKind = enum {
    dir,
    file,
    symlink,
};

pub const ExplorerGitStatus = enum {
    none,
    modified,
    added,
    deleted,
    untracked,
    ignored,
    conflict,
};

pub const ExplorerAction = enum {
    open,
    toggle_dir,
    new_file,
    rename,
    delete,
};

pub const ExplorerRequest = struct {
    action: ExplorerAction,
    /// Index into `FileExplorer.entries`.
    index: usize,
};

pub const ExplorerEntry = struct {
    name: []const u8,
    path: []const u8 = "",
    depth: u16 = 0,
    kind: ExplorerKind = .file,
    expanded: bool = false,
    git_status: ExplorerGitStatus = .none,
    errors: u16 = 0,
    warnings: u16 = 0,
    dirty: bool = false,
};
```
