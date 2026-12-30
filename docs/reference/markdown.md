# Markdown

`Markdown`: a document with headings, lists, tables, code, quotes and
links, read-only.

It reads the source again for each frame and allocates nothing.

![Markdown](../screenshots/markdown.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMarkdown(s: *Stage) !void {
    try s.widget(zui.Markdown{ .content =
        \\# Ramen
        \\A **rich** broth with *fresh* noodles. See the [menu](https://example.com).
        \\
        \\- [x] pork
        \\- [ ] egg
        \\
        \\```zig
        \\const n: u8 = 2;
        \\```
        \\
        \\| Size | Price |
        \\| --- | ---: |
        \\| small | 9 |
        \\| large | 12 |
    });
}
```

## Reference

From [`src/widget/markdown.zig`](../../src/widget/markdown.zig).

```zig
pub const Markdown = struct {
    content: []const u8,
    /// First visible row.
    scroll: usize = 0,
    focused: bool = true,
    colors: syntax.Colors = .{},
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    code_style: Style = Style.default.withFg(.yellow),
    link_style: Style = Style.default.withFg(.blue).withUnderline(),
    quote_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Pieces of differing style in one paragraph or cell. The text after
    /// the last one is left out.
    pub const max_spans = 256;

    /// Columns of a table past this many are left out.
    pub const max_columns = 16;

    /// Rows the document takes at this width.
    pub fn lineCount(self: Markdown, width: u16) usize;

    /// Where a block starts in the source, and on which row.
    pub const Mark = struct { at: usize = 0, row: usize = 0 };

    /// The first block after the start that stands on its own: the source
    /// from there on looks the same as a document. Text added at the end does
    /// not change what is before it. Null when there is none.
    pub fn nextBlock(self: Markdown, width: u16) ?Mark;

    /// Up, Down, paging, Home and End scroll. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *Markdown, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed. For
    /// clicks, see `linkAt`.
    pub fn handleMouse(self: *Markdown, event: MouseEvent, area: Rect) bool;

    /// The address of the link at a position, to open on a click.
    pub fn linkAt(self: Markdown, pos: geometry.Position, area: Rect) ?[]const u8;

    pub fn render(self: Markdown, area: Rect, buf: *Buffer) void;
};
```
