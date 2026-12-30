# CommitComposer

`CommitComposer`: a subject and a body for a commit, with a sign where the
subject gets too long and a line that says so.

![CommitComposer](../screenshots/commit_composer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCommitComposer(s: *Stage) !void {
    const subject = try s.once(zui.TextInput.init(s.arena));
    const body = try s.once(zui.TextArea.init(s.arena));
    if (s.first) {
        try subject.setText("Hold the soup until the table of the order is set");
        try body.setText("Orders could reach the kitchen without a table,\nand the soup then waited at the counter.\n\nFixes #214");
    }
    try s.widget(zui.git.CommitComposer{
        .subject = subject,
        .body = body,
        .note = "3 files staged, on main",
    });
}
```

## Reference

From [`src/widget/commit_composer.zig`](../../src/widget/commit_composer.zig).

```zig
pub const CommitComposer = struct {
    subject: *TextInput,
    body: *TextArea,
    part: Focus = .subject,
    /// Longer subjects are cut by many tools. 0 is without a limit.
    subject_limit: u16 = 50,
    sent: bool = false,
    focused: bool = true,
    /// What to say about the commit, such as the number of files.
    note: []const u8 = "",
    style: Style = .{},
    label_style: Style = Style.default.withDim(),
    over_style: Style = Style.default.withFg(.red).withUnderline(),

    /// Whether to commit, once.
    pub fn takeSent(self: *CommitComposer) bool;

    /// How many columns the subject is too long.
    pub fn excess(self: CommitComposer) u16;

    /// Enter and Down go from the subject to the body, and Up at its top goes
    /// back. Tab switches, and Ctrl+S commits when there is a subject.
    pub fn handleKey(self: *CommitComposer, key: Key) !bool;

    /// Goes to the part that is clicked.
    pub fn handleMouse(self: *CommitComposer, event: MouseEvent, area: Rect) bool;

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: CommitComposer, area: Rect) ?geometry.Position;

    pub fn render(self: CommitComposer, area: Rect, buf: *Buffer) void;
};
```
