# Scrollbar

`Scrollbar`: a track and thumb showing position within a longer list.

![Scrollbar](../screenshots/scrollbar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawScrollbar(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 19, 6), zui.List{
        .items = &.{ "Ramen", "Tomato Soup", "Hamburgers", "Currywurst", "Pasta", "Sushi", "Pho", "Tacos" },
        .selected = 3,
        .offset = 2,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
    _ = try s.on(s.at(19, 0, 1, 6), zui.Scrollbar{ .total = 8, .offset = 2, .arrows = true, .visible = 6 });
}
```

## Reference

From [`src/widget/scrollbar.zig`](../../src/widget/scrollbar.zig).

```zig
pub const Scrollbar = struct {
    /// Total number of items in the scrollable content.
    total: usize,
    /// Index of the first visible item.
    offset: usize = 0,
    orientation: enum { vertical, horizontal } = .vertical,
    track_symbol: []const u8 = "│",
    thumb_symbol: []const u8 = "█",
    style: Style = Style.default.withDim(),
    thumb_style: Style = .{},
    /// Items on screen, when that is not the length of the bar.
    visible: ?u16 = null,
    /// Draw nothing when everything fits.
    auto_hide: bool = false,
    /// Buttons at both ends that move by one item.
    arrows: bool = false,
    /// Move the thumb in eighths of a cell. Vertical bars only, and it
    /// draws blocks whatever `thumb_symbol` is.
    smooth: bool = false,

    pub fn render(self: Scrollbar, area: Rect, buf: *Buffer) void;

    /// A left press on the bar, or a drag, moves `offset` so the thumb sits
    /// under the pointer. Returns whether the event was consumed.
    ///
    /// A drag counts wherever the pointer is, so it does not end when the
    /// pointer slips off the bar. Pass one on only if its press was
    /// consumed here.
    pub fn handleMouse(self: *Scrollbar, event: MouseEvent, area: Rect) bool;
};
```
