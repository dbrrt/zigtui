# Button

`Button`: a focusable, activatable label.

![Button](../screenshots/button.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawButton(s: *Stage) !void {
    const book = try s.keep(zui.Button{ .label = "Book", .focused = true });
    try s.show(book, s.at(0, 0, book.width(), 1));
    const send = try s.keep(zui.Button{ .label = "Send", .busy = true });
    try s.show(send, s.at(book.width() + 1, 0, send.width(), 1));
    const cancel = try s.keep(zui.Button{ .label = "Cancel", .variant = .danger });
    try s.show(cancel, s.at(book.width() + send.width() + 2, 0, cancel.width(), 1));
}
```

## Reference

From [`src/widget/button.zig`](../../src/widget/button.zig).

```zig
pub const Button = struct {
    label: []const u8,
    focused: bool = false,
    disabled: bool = false,
    /// Working. Shows `busy_symbol` and does not react.
    busy: bool = false,
    /// Give it the frame of a `Spinner` to have it move.
    busy_symbol: []const u8 = "⋯",
    variant: enum { plain, primary, danger } = .plain,
    primary_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red),
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    left_bracket: []const u8 = "[ ",
    right_bracket: []const u8 = " ]",

    /// True when this key press activates the button, i.e. Enter or
    /// Space on a focused, enabled button. Buttons hold no state of
    /// their own, so the caller decides what activation means.
    pub fn handleKey(self: Button, key: Key) bool;

    /// True when this event activates the button: a left press on it.
    /// `area` is the one passed to `render`.
    pub fn handleMouse(self: Button, event: MouseEvent, area: Rect) bool;

    pub fn width(self: Button) u16;

    pub fn render(self: Button, area: Rect, buf: *Buffer) void;
};
```
