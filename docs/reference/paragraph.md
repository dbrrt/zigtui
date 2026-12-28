# Paragraph

`Paragraph`: multi-line text, plain or styled, with optional word
wrapping, alignment and scrolling.

![Paragraph](../screenshots/paragraph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawParagraph(s: *Stage) !void {
    try s.widget(zui.Paragraph{
        .lines = &.{.{ .spans = &.{
            .{ .text = "A terminal UI library for " },
            .{ .text = "Zig", .style = Style.default.withFg(.yellow).withBold() },
            .{ .text = ". Widgets draw into a " },
            .{ .text = "cell buffer", .style = Style.default.withUnderline() },
            .{ .text = "." },
        } }},
        .wrap = true,
    });
}
```

## Reference

From [`src/widget/paragraph.zig`](../../src/widget/paragraph.zig).

```zig
pub const Paragraph = struct {
    content: []const u8 = "",
    /// Styled lines, drawn instead of `content` when not empty.
    lines: []const rich.Line = &.{},
    style: Style = .{},
    alignment: Alignment = .left,
    /// Word-wrap long lines instead of clipping them.
    wrap: bool = false,
    /// First visible line, for scrolling.
    scroll: u16 = 0,
    /// Columns scrolled sideways. Has no effect with `wrap`.
    scroll_x: u16 = 0,
    /// Marks a line that was cut.
    ellipsis: []const u8 = "",

    pub fn render(self: Paragraph, area: Rect, buf: *Buffer) void;

    /// How many lines this paragraph needs at the given width. Useful
    /// for sizing a scrollbar or deciding a layout constraint.
    pub fn lineCount(self: Paragraph, width: u16) u16;

    /// The width of the longest line, for scrolling sideways.
    pub fn contentWidth(self: Paragraph) u16;
};

pub const Alignment = rich.Alignment;
```
