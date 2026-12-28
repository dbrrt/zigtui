# PinInput

`PinInput`: a code with one box per character.

![PinInput](../screenshots/pin_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPinInput(s: *Stage) !void {
    const pin = try s.keep(@as(zui.PinInput, .{ .group = 3, .focused = true }));
    if (s.first) pin.paste("190");
    try s.show(pin, s.area);
}
```

## Reference

From [`src/widget/pin_input.zig`](../../src/widget/pin_input.zig).

```zig
pub const PinInput = struct {
    /// Characters in the code, at most `max_len`.
    length: usize = 6,
    bytes: [max_len]u8 = undefined,
    len: usize = 0,
    /// Take letters as well.
    letters: bool = false,
    /// Show dots.
    secret: bool = false,
    /// Leave a wider gap after every this many boxes, 0 for none.
    group: usize = 0,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    pub const max_len = 12;

    pub fn text(self: *const PinInput) []const u8;

    pub fn isComplete(self: *const PinInput) bool;

    pub fn clear(self: *PinInput) void;

    /// Fills in a pasted code, leaving out blanks and dashes.
    pub fn paste(self: *PinInput, content: []const u8) void;

    /// Returns whether the key was consumed. Check `isComplete` after it.
    pub fn handleKey(self: *PinInput, key: Key) bool;

    pub fn width(self: *const PinInput) u16;

    pub fn cursorPosition(self: *const PinInput, area: Rect) ?geometry.Position;

    /// Boxes in 3 rows, or brackets when there are fewer.
    pub fn render(self: PinInput, area: Rect, buf: *Buffer) void;
};
```
