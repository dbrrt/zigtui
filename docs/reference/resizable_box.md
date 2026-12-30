# ResizableBox

`ResizableBox`: a bordered pane with draggable right/bottom edges and a
corner handle (`◢`), clamped between minimum and maximum dimensions.

![ResizableBox](../screenshots/resizable_box.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawResizableBox(s: *Stage) !void {
    try s.widget(zui.ResizableBox{
        .title = "Ticket #42",
        .width = 36,
        .height = 5,
        .content = "2x Tonkotsu Ramen\n1x Gyoza (6pc)\nTable 7 · no scallions",
    });
}
```

## Reference

From [`src/widget/resizable_box.zig`](../../src/widget/resizable_box.zig).

```zig
pub const ResizableBox = struct {
    title: []const u8 = "",
    content: []const u8 = "",
    width: u16 = 24,
    height: u16 = 6,
    min_width: u16 = 6,
    max_width: u16 = 120,
    min_height: u16 = 3,
    max_height: u16 = 40,
    show_size: bool = true,
    dragging: ResizeEdge = .none,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    border_style: Style = Style.default.withDim(),
    handle_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),

    /// Outer rectangle occupied by the box within `area`.
    pub fn boxArea(self: ResizableBox, area: Rect) Rect;

    /// Content rectangle inside the 1-cell border of `boxArea(area)`.
    pub fn innerArea(self: ResizableBox, area: Rect) Rect;

    /// Arrow keys (or `h`/`j`/`k`/`l`) grow and shrink the pane within bounds.
    pub fn handleKey(self: *ResizableBox, key: Key, area: Rect) bool;

    /// Dragging the right border, bottom border, or `◢` corner resizes the box.
    pub fn handleMouse(self: *ResizableBox, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ResizableBox, area: Rect, buf: *Buffer) void;
};

pub const ResizeEdge = enum { none, right, bottom, corner };
```
