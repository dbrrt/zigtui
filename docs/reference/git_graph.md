# GitGraph

`GitGraph`: commits with the lines of their branches.

![GitGraph](../screenshots/git_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGitGraph(s: *Stage) !void {
    try s.widget(zui.GitGraph{ .commits = &.{
        .{ .id = "7", .parents = &.{ "5", "6" }, .summary = "Merge soups", .refs = &.{"main"}, .author = "Kim" },
        .{ .id = "6", .parents = &.{"4"}, .summary = "Add ramen", .author = "Noor" },
        .{ .id = "5", .parents = &.{ "3", "t" }, .summary = "Merge drinks", .author = "Kim" },
        .{ .id = "t", .parents = &.{"3"}, .summary = "Add tea", .refs = &.{"drinks"}, .author = "Lee" },
        .{ .id = "4", .parents = &.{"3"}, .summary = "Add broth", .author = "Noor" },
        .{ .id = "3", .parents = &.{"2"}, .summary = "Fix prices", .author = "Kim" },
        .{ .id = "2", .summary = "First menu", .author = "Kim" },
    }, .author_width = 6, .selected = 1, .focused = true });
}
```

## Reference

From [`src/widget/git_graph.zig`](../../src/widget/git_graph.zig).

```zig
pub const GitGraph = struct {
    /// Children before their parents, as `git log --topo-order` gives them.
    commits: []const GitCommit,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    symbol: []const u8 = "●",
    merge_symbol: []const u8 = "◉",
    author_width: u16 = 0,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    marker_style: Style = Style.default.withFg(.yellow).withBold(),
    author_style: Style = Style.default.withDim(),

    /// Lines next to each other. Further ones are not drawn.
    pub const max_lanes = 32;

    /// Up, Down, paging, Home and End move. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *GitGraph, key: Key, area: Rect) bool;

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GitGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GitGraph, area: Rect, buf: *Buffer) void;
};

pub const GitCommit = struct {
    /// Any text that tells commits apart, such as the hash.
    id: []const u8,
    parents: []const []const u8 = &.{},
    summary: []const u8 = "",
    author: []const u8 = "",
    /// Branches and tags on it.
    refs: []const []const u8 = &.{},
};
```
