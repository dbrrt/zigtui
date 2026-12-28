# HexView

`HexView`: bytes in hexadecimal and as text, with one cursor in both.

![HexView](../screenshots/hex_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHexView(s: *Stage) !void {
    try s.widget(zui.HexView{ .content = "\x7fELF\x02\x01\x01\x00Ramen, Pasta\x00Tacos\x00\xff\xfe", .cursor = 8 });
}
```

## Reference

From [`src/widget/hex_view.zig`](../../src/widget/hex_view.zig).

```zig
pub const HexView = struct {
    content: []const u8,
    cursor: usize = 0,
    /// First visible row.
    offset: usize = 0,
    /// Bytes per row. 0 takes 16, or 8 or 4 where that is too wide.
    columns: u16 = 0,
    /// Address of the first byte.
    base: u64 = 0,
    focused: bool = true,
    style: Style = .{},
    offset_style: Style = Style.default.withDim(),
    /// Zero bytes, and those that are not text.
    muted_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),

    pub fn scrollToCursor(self: *HexView, area: Rect) void;

    /// Arrows and paging move the cursor, Home and End go to the ends of the
    /// row, and with Ctrl to those of the content. Returns whether the key
    /// was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *HexView, key: Key, area: Rect) bool;

    /// A left press on a byte, in either column, moves the cursor there, and
    /// the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *HexView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HexView, area: Rect, buf: *Buffer) void;
};
```
