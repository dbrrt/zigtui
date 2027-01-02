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
    /// Layered byte intervals drawn in order under the cursor.
    spans: []const HexSpan = &.{},
    /// Active copy/selection range, if any.
    selection: ?HexRange = null,
    focused: bool = true,
    style: Style = .{},
    offset_style: Style = Style.default.withDim(),
    /// Zero bytes, and those that are not text.
    muted_style: Style = Style.default.withDim(),
    selection_style: Style = Style.default.withFg(.black).withBg(.yellow).withUnderline(),
    cursor_style: Style = Style.default.withReverse(),

    pub fn scrollToCursor(self: *HexView, area: Rect) void;

    /// Arrows and paging move the cursor, Home and End go to the ends of the
    /// row, and with Ctrl to those of the content. Returns whether the key
    /// was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *HexView, key: Key, area: Rect) bool;

    /// Byte offset at screen cell `(x, y)` in either the hex or text column.
    pub fn byteAt(self: HexView, area: Rect, x: u16, y: u16) ?usize;

    /// A left press on a byte, in either column, moves the cursor there, and
    /// the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *HexView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HexView, area: Rect, buf: *Buffer) void;
};

/// A highlighted byte interval `[start..end)`, such as a protocol header or field.
pub const HexSpan = struct {
    start: usize,
    end: usize,
    style: Style,

    pub fn contains(self: HexSpan, index: usize) bool;
};

/// A half-open byte selection `[start..end)` for copy or export modes.
pub const HexRange = struct {
    start: usize,
    end: usize,

    pub fn ordered(self: HexRange) HexRange;

    pub fn contains(self: HexRange, index: usize) bool;
};
```
