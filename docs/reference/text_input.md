# TextInput

`TextInput`: a single-line editable field.

Owns its text buffer. Feed it key events with `handleKey`; it reports
whether it consumed the key so the caller can fall through to its own
bindings. `cursorPosition` tells the runtime where to park the
terminal cursor.

Shift with a moving key selects, as does dragging the mouse. Ctrl or Alt
with Left and Right goes by word. Ctrl-Z and Ctrl-Y undo and redo.
Ctrl-C and Ctrl-X keep the selection for Ctrl-V, and `takeCopied` hands
it to the terminal:

```zig
if (try self.name.handleKey(key)) {
    if (self.name.takeCopied()) |text| return .{ .copy = text };
    return .none;
}
```

![TextInput](../screenshots/text_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTextInput(s: *Stage) !void {
    const input = try s.once(zui.TextInput.init(s.arena));
    if (s.first) {
        try input.setText("ramen, extra egg");
        input.anchor = 7;
        input.placeholder = "what would you like?";
    }
    try s.show(input, s.area);
}
```

## Reference

From [`src/widget/text_input.zig`](../../src/widget/text_input.zig).

```zig
pub const TextInput = struct {
    value: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,
    /// Cursor as a byte offset into `value`; always on a codepoint
    /// boundary.
    cursor: usize = 0,
    /// Horizontal scroll offset in columns, for values wider than the field.
    offset: u16 = 0,
    placeholder: []const u8 = "",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),
    /// Only a focused input handles keys and shows a cursor.
    focused: bool = true,
    /// Renders every character as `mask` when set, for password entry.
    /// `initPassword` sets a sensible default.
    mask: ?u21 = null,
    /// Rejects insertions beyond this many bytes when set.
    max_len: ?usize = null,
    /// Other end of the selection, or null for none.
    anchor: ?usize = null,
    selection_style: Style = Style.default.withReverse(),
    /// Earlier entries, oldest first. Up and Down go through them.
    entries: []const []const u8 = &.{},
    recalled: ?usize = null,
    /// What was typed before going to an earlier entry.
    draft: std.ArrayList(u8) = .empty,
    history: edit.History = .{},
    clipboard: std.ArrayList(u8) = .empty,
    copied: bool = false,
    dragging: bool = false,

    pub fn init(allocator: std.mem.Allocator) TextInput;

    /// A masked field for password entry.
    pub fn initPassword(allocator: std.mem.Allocator) TextInput;

    pub fn deinit(self: *TextInput) void;

    pub fn text(self: *const TextInput) []const u8;

    /// Replaces the text. This cannot be undone.
    pub fn setText(self: *TextInput, new_text: []const u8) !void;

    pub fn clear(self: *TextInput) void;

    /// The selected text, empty when nothing is selected.
    pub fn selected(self: *const TextInput) []const u8;

    pub fn selectAll(self: *TextInput) void;

    /// Text that was just copied or cut, once. Valid until the next key.
    pub fn takeCopied(self: *TextInput) ?[]const u8;

    /// Inserts text from a `.paste` event. Line breaks become spaces, and
    /// what goes over `max_len` is left out.
    pub fn paste(self: *TextInput, pasted: []const u8) !void;

    /// Handles one key. Returns true if the key was consumed, so callers
    /// can pass unhandled keys (Enter, Tab, Escape) to their own logic.
    pub fn handleKey(self: *TextInput, key: Key) !bool;

    /// A left press moves the cursor, a drag selects, and a double click
    /// selects a word. Returns whether the event was consumed. `area` is the
    /// one passed to `render`.
    pub fn handleMouse(self: *TextInput, event: MouseEvent, area: Rect) bool;

    /// Scrolls so the cursor is visible in a field `width` columns wide.
    /// Call before `render` and before `cursorPosition`.
    pub fn scrollToCursor(self: *TextInput, width: u16) void;

    /// Where the terminal cursor belongs, given the field's area.
    /// Returns null when unfocused. Pass this to `Frame.setCursor`.
    pub fn cursorPosition(self: *const TextInput, area: Rect) ?Position;

    pub fn render(self: TextInput, area: Rect, buf: *Buffer) void;
};
```
