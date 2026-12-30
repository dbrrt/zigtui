# CitationList

`CitationList`: numbered sources behind an answer, with a preview of the
selected one and Enter or a click to open it.

![CitationList](../screenshots/citation_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCitationList(s: *Stage) !void {
    try s.widget(zui.ai.CitationList{
        .focused = true,
        .items = &.{
            .{ .title = "Kitchen dispatch rules", .source = "src/orders.zig:42", .snippet = "Hold hot broth until payment or override." },
            .{ .title = "Menu prep times", .source = "docs/soups.md:8", .snippet = "Ramen takes 6m; miso takes 3m." },
            .{ .title = "Table 9 receipt log", .source = "logs/pos.log:119", .snippet = "card terminal timed out after 15s" },
        },
    });
}
```

## Reference

From [`src/widget/citation_list.zig`](../../src/widget/citation_list.zig).

```zig
pub const CitationList = struct {
    items: []const Citation = &.{},
    selected: usize = 0,
    offset: usize = 0,
    activated: ?usize = null,
    show_snippet: bool = true,
    focused: bool = false,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    quote_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the index that was opened, once.
    pub fn takeActivated(self: *CitationList) ?usize;

    /// Arrow/page keys move, `1`–`9` jump and activate, and Enter activates
    /// the selected source.
    pub fn handleKey(self: *CitationList, key: Key, area: Rect) bool;

    /// A click selects a citation (a second click or double click opens it),
    /// and the wheel scrolls.
    pub fn handleMouse(self: *CitationList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CitationList, area: Rect, buf: *Buffer) void;
};

pub const Citation = struct {
    title: []const u8,
    /// Where it came from, such as `src/orders.zig:42` or a host name.
    source: []const u8 = "",
    /// Quoted excerpt shown when selected.
    snippet: []const u8 = "",
};
```
