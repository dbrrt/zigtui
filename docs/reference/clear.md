# Clear

`Clear` and `Dialog`: drawing on top of an already-composed frame.

Widgets draw in call order, so an overlay is just something rendered
last. `Clear` wipes whatever is underneath so the popup does not show
through; `geometry.centered` gives you the rectangle to put it in.

![Clear](../screenshots/clear.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawClear(s: *Stage) !void {
    try s.widget(zui.Paragraph{
        .content = "Ramen 12\nPasta 31\nTacos 0\nSushi 7\nPho 19\nWine 2",
    });
    _ = try s.on(s.at(8, 1, 14, 4), zui.Clear{});
    _ = try s.on(s.at(8, 1, 14, 4), zui.Block{ .title = " popup ", .borders = .plain });
}
```

## Reference

From [`src/widget/overlay.zig`](../../src/widget/overlay.zig).

```zig
/// Blanks a region. Render this before a popup so the content beneath
/// does not bleed through the gaps.
pub const Clear = struct {
    style: Style = .{},
    /// Keep the text and only tone it down. Use it on the whole screen,
    /// under a dialog.
    dim: bool = false,
    dim_style: Style = Style.default.withDim(),

    pub fn render(self: Clear, area: Rect, buf: *Buffer) void;
};
```
