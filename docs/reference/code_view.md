# CodeView

`CodeView`: source code in color, with line numbers and marked lines.

![CodeView](../screenshots/code_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeView(s: *Stage) !void {
    try s.widget(zui.CodeView{
        .content = "pub fn total(items: []const Item) u32 {\n    var sum: u32 = 0;\n    for (items) |item| sum += item.price;\n    // Tip not included.\n    return sum;\n}\n",
        .language = &zui.syntax.zig,
        .markers = &.{.{ .line = 3, .style = Style.default.withFg(.red) }},
        .highlighted = .{ 3, 3 },
        .highlighted_line_style = Style.default.withBg(.{ .indexed = 236 }),
    });
}
```

## Reference

From [`src/widget/code_view.zig`](../../src/widget/code_view.zig).

```zig
pub const CodeView = struct {
    content: []const u8,
    /// Null draws it in one color. See `syntax.Language.named`.
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    line_numbers: bool = true,
    /// Number of the first line, for an excerpt.
    first_line: usize = 1,
    /// Signs next to lines. Lines are numbered as on screen.
    markers: []const CodeMarker = &.{},
    /// Lines to stand out, from and to, as numbered on screen.
    highlighted: ?[2]usize = null,
    /// First visible line, counted from zero, and column.
    scroll: usize = 0,
    scroll_x: usize = 0,
    tab_width: u16 = 4,
    focused: bool = true,
    style: Style = .{},
    gutter_style: Style = Style.default.withDim(),
    highlighted_line_style: Style = Style.default.withBold(),

    pub fn lineCount(self: CodeView) usize;

    /// Scrolls so that a line, as numbered on screen, is in the middle.
    pub fn show(self: *CodeView, line: usize, area: Rect) void;

    /// The number of the line at a position.
    pub fn lineAt(self: CodeView, pos: geometry.Position, area: Rect) ?usize;

    /// Up, Down, paging, Home and End scroll, and Left and Right go
    /// sideways. Returns whether the key was consumed.
    pub fn handleKey(self: *CodeView, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *CodeView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeView, area: Rect, buf: *Buffer) void;
};

pub const CodeMarker = struct {
    line: usize,
    symbol: []const u8 = "●",
    style: Style = .{},
};
```
