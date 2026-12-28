# Prompt

`Prompt`: a boxed command line with an icon and an inline suggestion,
like the `:` prompt in k9s or vim.

The text lives in a `TextInput` the caller owns. Offer keys to that
input as usual, and call `complete` for the suggestion.

![Prompt](../screenshots/prompt.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPrompt(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("ord");
    const area = s.at(0, 0, 24, 3);
    const prompt = try s.keep(@as(zui.Prompt, .{ .input = input, .suggestion = "orders", .suggestions = &.{ "orders", "ordinals" }, .selected = 0 }));
    try s.show(prompt, area);
    prompt.renderPopup(prompt.popupArea(area, s.area), s.buf);
}
```

## Reference

From [`src/widget/prompt.zig`](../../src/widget/prompt.zig).

```zig
pub const Prompt = struct {
    input: *const TextInput,
    icon: []const u8 = "> ",
    /// The whole suggested value. The part past the typed text is drawn
    /// after it, when the cursor is at the end.
    suggestion: ?[]const u8 = null,
    /// Candidates to list next to the prompt, see `matching`.
    suggestions: []const []const u8 = &.{},
    /// The one that is picked, if any.
    selected: ?usize = null,
    selected_style: Style = Style.default.withReverse(),
    popup_style: Style = .{},
    /// Most rows the list shows before it scrolls.
    max_popup_height: u16 = 6,
    borders: BorderSet = .plain,
    style: Style = .{},
    icon_style: Style = .{},
    suggestion_style: Style = Style.default.withDim(),

    /// The first candidate that extends `typed`, or null. Nothing is
    /// suggested before the first character.
    pub fn complete(typed: []const u8, candidates: []const []const u8) ?[]const u8;

    /// The candidates that start with `typed`, in `out`. All of them while
    /// nothing is typed.
    pub fn matching(typed: []const u8, candidates: []const []const u8, out: [][]const u8) [][]const u8;

    /// Where Up and Down take `selected`. Up from the first goes back to the
    /// text. Null when the key is not one of them.
    pub fn moveSelected(self: Prompt, key: Key) ?(?usize);

    /// Where the list goes: under the prompt, or above it when there is more
    /// room. Empty when there is nothing to list.
    pub fn popupArea(self: Prompt, area: Rect, screen: Rect) Rect;

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: Prompt, area: Rect, buf: *Buffer) void;

    /// Where the text goes. Pass its width to `TextInput.scrollToCursor`.
    pub fn inputArea(self: Prompt, area: Rect) Rect;

    pub fn cursorPosition(self: Prompt, area: Rect) ?Position;

    pub fn render(self: Prompt, area: Rect, buf: *Buffer) void;
};
```
