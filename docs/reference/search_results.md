# SearchResults

`SearchResults`: the matches of a search in many files, each with its
line, and what replacing would make of it.

![SearchResults](../screenshots/search_results.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSearchResults(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false, true });
    try s.widget(zui.code.SearchResults{
        .selected = 1,
        .folded = folded,
        .replacement = "seat",
        .files = &.{
            .{ .path = "src/orders.zig", .items = &.{
                .{ .line = 9, .text = "    table: u8,", .start = 4, .end = 9 },
                .{ .line = 31, .text = "    try carry(soup, order.table);", .start = 26, .end = 31 },
            } },
            .{ .path = "src/kitchen.zig", .items = &.{
                .{ .line = 42, .text = "const table: u32 = 7;", .start = 6, .end = 11 },
            } },
            .{ .path = "docs/seating.md", .items = &.{
                .{ .line = 3, .text = "Every table has a number.", .start = 6, .end = 11 },
            } },
        },
    });
}
```

## Reference

From [`src/widget/search_results.zig`](../../src/widget/search_results.zig).

```zig
pub const SearchResults = struct {
    files: []const SearchFile = &.{},
    /// Which files are folded, one for each. The caller's memory.
    folded: []bool = &.{},
    /// Shows each line as it would be after replacing the match with this.
    replacement: ?[]const u8 = null,
    /// Counts the visible rows, with those of the files.
    selected: usize = 0,
    offset: usize = 0,
    opened: ?rows.Place = null,
    focused: bool = true,
    empty_text: []const u8 = "No results",
    style: Style = .{},
    path_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    match_style: Style = Style.default.withFg(.yellow).withBold(),
    removed_style: Style = .{ .fg = .red, .mods = .{ .crossed_out = true } },
    added_style: Style = Style.default.withFg(.green).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The file and the match to go to, once.
    pub fn takeOpened(self: *SearchResults) ?rows.Place;

    pub fn count(self: SearchResults) usize;

    /// The arrow and paging keys move, Left and Right fold a file, and Enter
    /// opens a match or folds a file.
    pub fn handleKey(self: *SearchResults, key: Key, area: Rect) bool;

    /// A click opens a match or folds a file, and the wheel scrolls.
    pub fn handleMouse(self: *SearchResults, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SearchResults, area: Rect, buf: *Buffer) void;
};

pub const SearchHit = struct {
    line: usize,
    text: []const u8,
    /// Bytes of `text` that match, from and up to.
    start: usize,
    end: usize,
};

pub const SearchFile = struct {
    path: []const u8,
    items: []const SearchHit,
};
```
