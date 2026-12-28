# MaskedInput

`MaskedInput`: text that follows a pattern, such as a phone number.

In the pattern `#` stands for a digit, `A` for a letter and `*` for
either. Everything else is there already:

```zig
phone: zui.MaskedInput = .{ .pattern = "(###) ###-####" },
address: zui.MaskedInput = .{ .pattern = "###.###.###.###" },
```

![MaskedInput](../screenshots/masked_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMaskedInput(s: *Stage) !void {
    const phone = try s.keep(@as(zui.MaskedInput, .{ .pattern = "(###) ###-####" }));
    if (s.first) phone.setText("55512");
    try s.show(phone, s.at(0, 0, 24, 1));
    const date = try s.keep(@as(zui.MaskedInput, .{ .pattern = "####-##-##" }));
    if (s.first) date.setText("2027");
    try s.show(date, s.at(0, 1, 24, 1));
}
```

## Reference

From [`src/widget/masked_input.zig`](../../src/widget/masked_input.zig).

```zig
pub const MaskedInput = struct {
    /// Up to `max_len` ASCII characters. The rest is ignored.
    pattern: []const u8,
    /// What is typed at each place of the pattern, or 0.
    typed: [max_len]u8 = @splat(0),
    /// A place in the pattern, or its end.
    cursor: usize = 0,
    focused: bool = false,
    /// Shown where something is missing.
    blank: []const u8 = "_",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),

    pub const max_len = 64;

    /// Whether every place is filled.
    pub fn isComplete(self: *const MaskedInput) bool;

    /// What was typed, without the pattern. `out` needs `max_len` bytes.
    pub fn typedText(self: *const MaskedInput, out: []u8) []const u8;

    /// The text with its pattern, without the places left blank. This makes
    /// `10.0.0.1` of a pattern with room for more. `out` needs `max_len`
    /// bytes.
    pub fn value(self: *const MaskedInput, out: []u8) []const u8;

    pub fn clear(self: *MaskedInput) void;

    /// Replaces the text, with or without the pattern in it.
    pub fn setText(self: *MaskedInput, content: []const u8) void;

    /// Types what fits of a pasted text.
    pub fn paste(self: *MaskedInput, content: []const u8) void;

    /// Returns whether the key was consumed. A character that does not fit
    /// is consumed too, and does nothing.
    pub fn handleKey(self: *MaskedInput, key: Key) bool;

    /// A left press moves the cursor. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *MaskedInput, event: MouseEvent, area: Rect) bool;

    pub fn cursorPosition(self: *const MaskedInput, area: Rect) ?geometry.Position;

    pub fn render(self: MaskedInput, area: Rect, buf: *Buffer) void;
};
```
