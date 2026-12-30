# FindReplaceBar

`FindReplaceBar`: the search field of an editor, with its switches, the
number of matches, and a second row for replacing.

![FindReplaceBar](../screenshots/find_replace_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFindReplaceBar(s: *Stage) !void {
    const query = try s.once(zui.TextInput.init(s.arena));
    const replacement = try s.once(zui.TextInput.init(s.arena));
    if (s.first) {
        try query.setText("table");
        try replacement.setText("seat");
    }
    try s.widget(zui.code.FindReplaceBar{
        .query = query,
        .replacement = replacement,
        .options = .{ .whole_word = true },
        .match = 2,
        .matches = 14,
    });
}
```

## Reference

From [`src/widget/find_replace_bar.zig`](../../src/widget/find_replace_bar.zig).

```zig
pub const FindReplaceBar = struct {
    query: *TextInput,
    /// Shows the second row.
    replacement: ?*TextInput = null,
    options: FindOptions = .{},
    /// The match that is selected, counted from zero, and how many there are.
    match: ?usize = null,
    matches: usize = 0,
    in_replacement: bool = false,
    focused: bool = true,
    action: ?Action = null,
    style: Style = .{},
    label_style: Style = Style.default.withDim(),
    input_style: Style = Style.default.withUnderline(),
    on_style: Style = Style.default.withReverse(),
    none_style: Style = Style.default.withFg(.red),

    pub const Action = enum { search, next, previous, replace, replace_all, close };

    /// What to do after a key or a click, once.
    pub fn takeAction(self: *FindReplaceBar) ?Action;

    /// Enter goes to the next match and Shift+Enter to the one before. In the
    /// second field Enter replaces, and with Alt it replaces all. Tab changes
    /// between the fields, Alt+C, Alt+W and Alt+R are the switches, and
    /// Escape closes.
    pub fn handleKey(self: *FindReplaceBar, key: Key) !bool;

    /// Clicks on the fields, the switches and the buttons.
    pub fn handleMouse(self: *FindReplaceBar, event: MouseEvent, area: Rect) bool;

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: FindReplaceBar, area: Rect) ?geometry.Position;

    pub fn render(self: FindReplaceBar, area: Rect, buf: *Buffer) void;
};

pub const FindOptions = struct {
    match_case: bool = false,
    whole_word: bool = false,
    /// Left to the application: the library has no regular expressions.
    regex: bool = false,
};

/// The next match in `content` that starts at `from` or later, by its bytes
/// from and up to. For plain text only, and ignoring case for ASCII only.
pub fn findNext(content: []const u8, query: []const u8, from: usize, options: FindOptions) ?[2]usize;
```
