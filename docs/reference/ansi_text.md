# AnsiText

`AnsiText`: program output, drawn with the colors it was written in.

`Paragraph` styles its whole content at once and draws escape sequences
as text. This widget applies SGR sequences (`ESC [ ... m`), drops every
other control sequence, and wraps at the column. Use it for logs and
captured command output.

![AnsiText](../screenshots/ansi_text.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAnsiText(s: *Stage) !void {
    try s.widget(zui.AnsiText{
        .content = "\x1b[32mINFO\x1b[0m  listening on :8080\n" ++
            "\x1b[33mWARN\x1b[0m  slow query\n" ++
            "\x1b[1;31mERROR\x1b[0m connection reset",
    });
}
```

## Reference

From [`src/widget/ansi_text.zig`](../../src/widget/ansi_text.zig).

```zig
pub const AnsiText = struct {
    content: []const u8,
    /// Style of text no sequence has colored, and what a reset returns to.
    style: Style = .{},
    /// Continue long lines on the next row instead of clipping them.
    wrap: bool = true,
    /// First visible row, counted after wrapping.
    scroll: usize = 0,
    /// Show the end of the content, whatever `scroll` is.
    follow: bool = false,
    /// Text to mark wherever it occurs, in either case.
    highlight: []const u8 = "",
    match_style: Style = Style.default.withReverse(),

    pub fn render(self: AnsiText, area: Rect, buf: *Buffer) void;

    /// The target of the link at a position, to open on a click. `area` is
    /// the one passed to `render`.
    pub fn linkAt(self: AnsiText, pos: geometry.Position, area: Rect) ?[]const u8;

    /// The first row from `from` on with a match of `highlight`, to scroll
    /// to.
    pub fn findMatch(self: AnsiText, width: u16, from: usize) ?usize;

    /// Rows the content takes at this width. A final newline does not
    /// start another row.
    pub fn lineCount(self: AnsiText, width: u16) usize;
};
```
