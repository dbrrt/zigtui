# Minimap

`Minimap`: the shape of a whole file in a few columns, with the part on
screen marked. One character of it stands for four lines.

![Minimap](../screenshots/minimap.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMinimap(s: *Stage) !void {
    const code = @embedFile("stage.zig");
    const view = try s.keep(zui.CodeView{ .content = code, .language = zui.syntax.Language.named("zig"), .scroll = 34 });
    const map = try s.keep(zui.code.Minimap{ .content = code, .top = view.scroll, .visible = s.area.height, .marks = &.{.{ .line = 47 }} });
    const parts = s.at(s.area.width -| 10, 0, 10, s.area.height);
    try s.show(map, parts);
    view.scroll = map.top;
    try s.show(view, s.at(0, 0, s.area.width -| 11, s.area.height));
}
```

## Reference

From [`src/widget/minimap.zig`](../../src/widget/minimap.zig).

```zig
pub const Minimap = struct {
    content: []const u8 = "",
    /// The first line on screen, counted from zero, and how many there are.
    top: usize = 0,
    visible: u16 = 0,
    /// Lines to point out, such as errors or matches.
    marks: []const Mark = &.{},
    /// Columns of the file in one column of dots.
    scale: u16 = 2,
    tab_width: u16 = 4,
    style: Style = Style.default.withDim(),
    visible_style: Style = Style.default.withReverse(),
    mark_symbol: []const u8 = "◆",
    dragging: bool = false,

    pub const Mark = struct { line: usize, style: Style = Style.default.withFg(.red) };

    pub fn lineCount(self: Minimap) usize;

    /// A press or a drag puts the lines there in the middle of the screen,
    /// and the wheel scrolls. Both change `top`: scroll the editor to it.
    pub fn handleMouse(self: *Minimap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Minimap, area: Rect, buf: *Buffer) void;
};
```
