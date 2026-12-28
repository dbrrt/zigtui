# TagInput

`TagInput`: several values, entered one after the other and removable.

The tags are kept in fixed storage inside of it. The text being typed is
in a `TextInput` from your model.

![TagInput](../screenshots/tag_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTagInput(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("mis");
    const tags = try s.keep(@as(zui.TagInput, .{ .input = input, .focused = true }));
    if (s.first) tags.paste("egg,nori,corn");
    try s.show(tags, s.area);
}
```

## Reference

From [`src/widget/tag_input.zig`](../../src/widget/tag_input.zig).

```zig
pub const TagInput = struct {
    input: *TextInput,
    bytes: [max_bytes]u8 = undefined,
    /// Where each tag ends in `bytes`.
    ends: [max_tags]u16 = undefined,
    len: usize = 0,
    /// The tag that Left and Right went to, or null when typing.
    selected: ?usize = null,
    focused: bool = false,
    /// Also ends a tag, besides Enter.
    separator: u21 = ',',
    tag_style: Style = Style.default.withReverse(),
    selected_style: Style = Style.default.withReverse().withBold().withUnderline(),

    pub const max_tags = 32;

    /// Of all tags together.
    pub const max_bytes = 1024;

    pub fn get(self: *const TagInput, i: usize) []const u8;

    pub fn has(self: *const TagInput, tag: []const u8) bool;

    /// Adds a tag, without the blanks around it. Returns false when it is
    /// empty, already there, or too much.
    pub fn add(self: *TagInput, content: []const u8) bool;

    pub fn remove(self: *TagInput, i: usize) void;

    /// Adds what is typed. Returns whether there was a tag in it.
    pub fn commit(self: *TagInput) bool;

    /// Enter or the separator adds a tag. Left from the start of the text
    /// goes to the tags, where Backspace and Delete remove. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *TagInput, key: Key) !bool;

    /// Adds the tags in pasted text, split at separators and line ends.
    pub fn paste(self: *TagInput, content: []const u8) void;

    /// Rows needed at this width.
    pub fn height(self: *const TagInput, width: u16) u16;

    /// A press on the × of a tag removes it, and one on its name selects it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *TagInput, event: MouseEvent, area: Rect) bool;

    pub fn cursorPosition(self: *const TagInput, area: Rect) ?geometry.Position;

    pub fn render(self: TagInput, area: Rect, buf: *Buffer) void;
};
```
