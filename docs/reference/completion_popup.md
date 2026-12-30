# CompletionPopup

`CompletionPopup`: what the word at the cursor could become, best match
first, with the documentation of the selected entry at the side.

![CompletionPopup](../screenshots/completion_popup.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCompletionPopup(s: *Stage) !void {
    try s.widget(zui.code.CompletionPopup{
        .query = "ap",
        .items = &.{
            .{ .label = "append", .kind = .function, .detail = "!void", .documentation = "Adds one item. The list grows when it is full." },
            .{ .label = "appendSlice", .kind = .function, .detail = "!void", .documentation = "Adds all items of a slice." },
            .{ .label = "appendAssumeCapacity", .kind = .function, .detail = "void", .documentation = "Adds one item without growing." },
            .{ .label = "capacity", .kind = .field, .detail = "usize", .documentation = "Items there is memory for." },
        },
    });
}
```

## Reference

From [`src/widget/completion_popup.zig`](../../src/widget/completion_popup.zig).

```zig
pub const CompletionPopup = struct {
    items: []const CompletionItem = &.{},
    /// What was typed of the word.
    query: []const u8 = "",
    /// Counted among the matches.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `items`, see `takePicked`.
    picked: ?usize = null,
    is_open: bool = true,
    focused: bool = true,
    /// The documentation needs at least 40 columns in all.
    show_documentation: bool = true,
    max_rows: u16 = 8,
    borders: BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    kind_style: Style = Style.default.withFg(.cyan),
    detail_style: Style = Style.default.withDim(),
    match_style: Style = Style.default.withBold().withUnderline(),
    selected_style: Style = Style.default.withReverse(),

    /// The entry to insert, once.
    pub fn takePicked(self: *CompletionPopup) ?usize;

    /// Rows to give it, with the borders. 0 when there is nothing to show.
    pub fn height(self: CompletionPopup) u16;

    /// Up and Down move, Enter and Tab pick, and Escape closes. Other keys
    /// are left for the editor.
    pub fn handleKey(self: *CompletionPopup, key: Key, area: Rect) bool;

    /// A click picks an entry, and the wheel scrolls.
    pub fn handleMouse(self: *CompletionPopup, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CompletionPopup, area: Rect, buf: *Buffer) void;
};

pub const CompletionItem = struct {
    label: []const u8,
    kind: Kind = .text,
    /// A type or signature, at the right.
    detail: []const u8 = "",
    documentation: []const u8 = "",

    pub const Kind = enum {
        text,
        function,
        variable,
        field,
        type,
        keyword,
        constant,
        module,
        snippet,
    };
};

/// More matches than this are not shown.
pub const max_matches = 128;
```
