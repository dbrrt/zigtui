# SavedQueriesTree

`SavedQueriesTree`: shared and personal SQL snippets browser with folder
tags, bind-variable count badges, and last-execution duration indicator.

![SavedQueriesTree](../screenshots/saved_queries_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSavedQueriesTree(s: *Stage) !void {
    try s.widget(zui.db.SavedQueriesTree{
        .workspace_name = "Saved SQL Snippets",
        .queries = &.{
            .{ .folder_tag = "finance", .query_title = "food_cost_margin", .scope = .shared_team, .bind_var_count = 2, .last_run_ms = 145 },
            .{ .folder_tag = "cellar", .query_title = "vintage_par_alert", .scope = .shared_team, .bind_var_count = 1, .last_run_ms = 82 },
            .{ .folder_tag = "chef", .query_title = "spoilage_outliers", .scope = .personal, .bind_var_count = 3, .last_run_ms = 1_640 },
        },
    });
}
```

## Reference

From [`src/widget/saved_queries_tree.zig`](../../src/widget/saved_queries_tree.zig).

```zig
pub const SavedQueriesTree = struct {
    workspace_name: []const u8 = "Saved SQL Snippets",
    slow_threshold_ms: u32 = 1_000,
    queries: []const SavedQueryRow = &.{},
    selected: usize = 0,
    run_requested: ?usize = null,
    show_folders: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No saved SQL queries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    folder_accent_style: Style = Style.default.withFg(.magenta),
    bind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sharedQueryCount(self: SavedQueriesTree) usize;

    pub fn takeRun(self: *SavedQueriesTree) ?usize;

    pub fn handleKey(self: *SavedQueriesTree, key: Key) bool;

    pub fn handleMouse(self: *SavedQueriesTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SavedQueriesTree, area: Rect, buf: *Buffer) void;
};

pub const QuerySnippetScope = enum {
    shared_team,
    personal,
};

pub const SavedQueryRow = struct {
    folder_tag: []const u8,
    query_title: []const u8,
    scope: QuerySnippetScope = .shared_team,
    bind_var_count: u8 = 0,
    last_run_ms: u32 = 0,
};
```
