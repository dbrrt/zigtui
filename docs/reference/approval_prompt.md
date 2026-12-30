# ApprovalPrompt

`ApprovalPrompt`: asks before something is done, and shows exactly what.

```zig
if (self.approval.handleKey(key, area)) {
    if (self.approval.takeAnswer()) |choice| switch (choice) {
        0 => try self.runOnce(),
        1 => try self.runAlways(),
        else => self.decline(),
    };
}
```

When the request does not fit, it says how much is out of sight.

![ApprovalPrompt](../screenshots/approval_prompt.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawApprovalPrompt(s: *Stage) !void {
    try s.widget(zui.ai.ApprovalPrompt{
        .title = "Run this command?",
        .request = "git push origin menu",
        .reason = "Sends 3 commits to the server.",
    });
}
```

## Reference

From [`src/widget/approval_prompt.zig`](../../src/widget/approval_prompt.zig).

```zig
pub const ApprovalPrompt = struct {
    title: []const u8 = "Allow this?",
    /// What will be done, such as the whole command.
    request: []const u8,
    /// Why, or what it leads to.
    reason: []const u8 = "",
    level: Level = .warning,
    choices: []const ApprovalChoice = &.{
        .{ .label = "Allow once", .key = 'y' },
        .{ .label = "Always allow", .key = 'a' },
        .{ .label = "Deny", .key = 'n' },
    },
    selected: usize = 0,
    /// The choice that Escape stands for.
    declined: ?usize = 2,
    answer: ?usize = null,
    /// First visible row of the request.
    scroll: usize = 0,
    focused: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    reason_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    selected_symbol: []const u8 = "❯ ",

    /// The number of the choice that was made, once.
    pub fn takeAnswer(self: *ApprovalPrompt) ?usize;

    /// Rows it takes to show all of it.
    pub fn height(self: ApprovalPrompt, width: u16) u16;

    /// Up and Down choose, Enter answers, and so do the keys of the choices.
    /// Escape declines. PageUp and PageDown scroll the request. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *ApprovalPrompt, key: Key, area: Rect) bool;

    /// A left press on a choice answers with it, and the wheel scrolls the
    /// request. Returns whether the event was consumed. `area` is the one
    /// passed to `render`.
    pub fn handleMouse(self: *ApprovalPrompt, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ApprovalPrompt, area: Rect, buf: *Buffer) void;
};

pub const ApprovalChoice = struct {
    label: []const u8,
    /// Answers with this choice right away.
    key: ?u21 = null,
};
```
