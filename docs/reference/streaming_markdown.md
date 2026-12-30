# StreamingMarkdown

`StreamingMarkdown`: a Markdown document that arrives in pieces, such as
the answer of a language model.

```zig
try self.answer.append(piece);
self.answer.fit(area);
// And at the end:
try self.answer.finish();
```

Markup that is not complete yet is closed or held back, so that no stray
`**` shows up and goes away again. The view stays at the end unless the
reader has scrolled up. After `fit`, only the last block is read again when
text is added.

![StreamingMarkdown](../screenshots/streaming_markdown.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStreamingMarkdown(s: *Stage) !void {
    const answer = try s.once(@as(zui.ai.StreamingMarkdown, .init(s.arena)));
    if (s.first) try answer.append(
        \\## Why the soup is late
        \\
        \\The kitchen waits for **two** orders:
        \\
        \\- table 7, see `orders.zig`
        \\- table 9, which is *not pa
    );
    answer.fit(s.area);
    try s.show(answer, s.area);
}
```

## Reference

From [`src/widget/streaming_markdown.zig`](../../src/widget/streaming_markdown.zig).

```zig
pub const StreamingMarkdown = struct {
    allocator: std.mem.Allocator,
    /// All that has arrived.
    value: std.ArrayList(u8) = .empty,
    /// What is drawn: the start of `value`, then what closes it.
    shown: std.ArrayList(u8) = .empty,
    source: Source = .{},
    layout: Layout = .{},
    /// First visible row, or null to follow the end.
    at: ?usize = null,
    focused: bool = true,
    /// Whether more is to come. Set by `append` and `finish`.
    streaming: bool = true,
    /// Shown at the end while more is to come.
    streaming_symbol: []const u8 = "▌",
    colors: syntax.Colors = .{},
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    code_style: Style = Style.default.withFg(.yellow),
    link_style: Style = Style.default.withFg(.blue).withUnderline(),
    quote_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    pub fn init(allocator: std.mem.Allocator) StreamingMarkdown;

    pub fn deinit(self: *StreamingMarkdown) void;

    /// All that has arrived, as it was.
    pub fn text(self: *const StreamingMarkdown) []const u8;

    /// Starts over with an empty document.
    pub fn clear(self: *StreamingMarkdown) void;

    /// Adds a piece. It may end anywhere, also within a character. Without
    /// memory for it nothing changes.
    pub fn append(self: *StreamingMarkdown, piece: []const u8) !void;

    /// Nothing more will come: shows the text as it is.
    pub fn finish(self: *StreamingMarkdown) !void;

    /// Finds the blocks for the width of `area`. Call it after adding text and
    /// when the size changes. Without it, all of the text is read for each
    /// frame.
    pub fn fit(self: *StreamingMarkdown, area: Rect) void;

    /// Rows the document takes at this width.
    pub fn lineCount(self: *const StreamingMarkdown, width: u16) usize;

    /// Up, Down, paging, Home and End scroll. At the end it follows the text
    /// again. Returns whether the key was consumed.
    pub fn handleKey(self: *StreamingMarkdown, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed. For
    /// clicks, see `linkAt`.
    pub fn handleMouse(self: *StreamingMarkdown, event: MouseEvent, area: Rect) bool;

    /// The address of the link at a position, to open on a click.
    pub fn linkAt(self: *const StreamingMarkdown, pos: geometry.Position, area: Rect) ?[]const u8;

    pub fn render(self: StreamingMarkdown, area: Rect, buf: *Buffer) void;
};
```
