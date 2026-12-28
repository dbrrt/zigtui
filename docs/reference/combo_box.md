# ComboBox

`ComboBox`: free text with a list of suggestions that match it.

It edits a `TextInput` from your model. Like `Select`, it draws in two
parts: `render` the field, and `renderPopup` last, over the rest.

![ComboBox](../screenshots/combo_box.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawComboBox(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("pa");
    const field = s.at(0, 0, 24, 1);
    const combo = try s.keep(@as(zui.ComboBox, .{ .input = input, .options = &.{ "Ramen", "Pasta", "Tacos", "Pad thai" }, .is_open = true, .highlight = 1, .focused = true }));
    try s.show(combo, field);
    combo.renderPopup(combo.popupArea(field, s.area), s.buf);
}
```

## Reference

From [`src/widget/combo_box.zig`](../../src/widget/combo_box.zig).

```zig
pub const ComboBox = struct {
    input: *TextInput,
    options: []const []const u8,
    is_open: bool = false,
    /// The suggestion the cursor is on, counted among those that match. Null
    /// while it is in the text.
    highlight: ?usize = null,
    offset: usize = 0,
    focused: bool = false,
    max_popup_height: u16 = 6,
    borders: BorderSet = .plain,
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withBold(),
    arrow_style: Style = Style.default.withDim(),

    pub fn matchCount(self: *const ComboBox) usize;

    /// Whether the text is one of the options.
    pub fn isOption(self: *const ComboBox) bool;

    pub fn close(self: *ComboBox) void;

    /// Typing edits the text and opens the list. Down goes into it, Enter
    /// takes the suggestion under the cursor, Escape closes it. Returns
    /// whether the key was consumed. Enter on the text itself is not, so it
    /// can submit.
    pub fn handleKey(self: *ComboBox, key: Key) !bool;

    /// A press in the field moves the cursor, or on the arrow opens the
    /// list. One on a suggestion takes it, and one elsewhere closes the
    /// list. `field` and `popup` are the areas passed to `render` and
    /// `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *ComboBox, event: MouseEvent, field: Rect, popup: Rect) !bool;

    pub fn cursorPosition(self: *const ComboBox, area: Rect) ?geometry.Position;

    pub fn render(self: ComboBox, area: Rect, buf: *Buffer) void;

    /// Where the list goes, under the field or above it. Empty when closed.
    pub fn popupArea(self: ComboBox, field: Rect, screen: Rect) Rect;

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: ComboBox, area: Rect, buf: *Buffer) void;
};
```
