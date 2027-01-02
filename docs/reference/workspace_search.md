# WorkspaceSearch

`WorkspaceSearch`: VS Code-style Search sidebar header (`Ctrl+Shift+F`)
with query and collapsible replace inputs, Match Case (`Aa`), Whole Word
(`ab`), and Regex (`.*`) toggles, include/exclude globs, and match summary.

![WorkspaceSearch](../screenshots/workspace_search.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorkspaceSearch(s: *Stage) !void {
    try s.widget(zui.code.WorkspaceSearch{
        .show_replace = true,
        .show_files = true,
        .match_case = true,
        .use_regex = true,
        .match_count = 42,
        .file_count = 8,
    });
}
```

## Reference

From [`src/widget/workspace_search.zig`](../../src/widget/workspace_search.zig).

```zig
/// Search & Replace sidebar form for workspace-wide text search.
pub const WorkspaceSearch = struct {
    query: Filter = .{},
    replace: Filter = .{},
    include: Filter = .{},
    exclude: Filter = .{},
    active_field: SearchField = .query,
    show_replace: bool = false,
    show_files: bool = false,
    match_case: bool = false,
    whole_word: bool = false,
    use_regex: bool = false,
    /// Match count reported by the caller after running a search.
    match_count: usize = 0,
    /// File count reported by the caller after running a search.
    file_count: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    pending: ?WorkspaceSearchAction = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    on_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold(),
    off_style: Style = Style.default.withDim(),
    placeholder_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last search/replace/clear request, once.
    pub fn takeAction(self: *WorkspaceSearch) ?WorkspaceSearchAction;

    pub fn handleKey(self: *WorkspaceSearch, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *WorkspaceSearch, event: MouseEvent, area: Rect) bool;

    /// Where to park the terminal cursor when an input field is focused.
    pub fn cursorPosition(self: WorkspaceSearch, area: Rect) ?Position;

    pub fn render(self: WorkspaceSearch, area: Rect, buf: *Buffer) void;
};

/// Active input field inside `WorkspaceSearch`.
pub const SearchField = enum {
    query,
    replace,
    include,
    exclude,
};

/// User intent emitted by `WorkspaceSearch`.
pub const WorkspaceSearchAction = enum {
    search,
    replace_all,
    clear,
};
```
