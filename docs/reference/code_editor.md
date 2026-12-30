# CodeEditor

`CodeEditor`: a `TextArea` for code. It closes brackets, indents, turns
lines into comments and marks the bracket that belongs to the one at the
cursor.

![CodeEditor](../screenshots/code_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeEditor(s: *Stage) !void {
    const area = try s.once(zui.TextArea.init(s.arena));
    if (s.first) {
        try area.setText(
            \\fn serve(order: Order) !void {
            \\    // Soup first, it gets cold.
            \\    if (order.soup) |soup| {
            \\        try carry(soup, order.table);
            \\    }
            \\}
        );
        area.language = zui.syntax.Language.named("zig");
        area.line_numbers = true;
        area.cursor = std.mem.indexOf(u8, area.text(), "(soup, ").?;
    }
    const editor = try s.keep(zui.code.CodeEditor{ .area = area });
    editor.fit(s.area);
    try s.show(editor, s.area);
}
```

## Reference

From [`src/widget/code_editor.zig`](../../src/widget/code_editor.zig).

```zig
pub const CodeEditor = struct {
    /// Holds the text. Set `language`, `line_numbers` and `markers` there.
    area: *TextArea,
    /// Starts a comment, for Ctrl+/. Empty turns that off.
    comment: []const u8 = "//",
    /// Indent with tabs instead of spaces.
    tabs: bool = false,
    auto_close: bool = true,
    focused: bool = true,
    line_style: Style = Style.default.withBold(),
    bracket_style: Style = Style.default.withReverse(),

    /// The keys of `TextArea`. Also, Tab and Shift+Tab indent the selected
    /// lines, Ctrl+/ turns them into comments, and Enter between two brackets
    /// opens a line for the block.
    pub fn handleKey(self: *CodeEditor, key: Key) !bool;

    pub fn handleMouse(self: *CodeEditor, event: MouseEvent, area: Rect) bool;

    /// Scrolls so the cursor is visible. Call it after a key was handled.
    pub fn fit(self: *CodeEditor, area: Rect) void;

    pub fn cursorPosition(self: CodeEditor, area: Rect) ?geometry.Position;

    /// The bracket that belongs to the one at the cursor or before it. Those
    /// in strings and comments count too.
    pub fn matchingBracket(self: CodeEditor) ?usize;

    pub fn render(self: CodeEditor, area: Rect, buf: *Buffer) void;
};
```
