# EmptyState

`EmptyState`: what to show in place of a list with nothing in it, and
what to do about it.

![EmptyState](../screenshots/empty_state.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEmptyState(s: *Stage) !void {
    try s.widget(zui.EmptyState{
        .icon = "∅",
        .title = "No orders yet",
        .message = .{ .text = "New ones show up here." },
        .action = "Add one",
        .focused = true,
    });
}
```

## Reference

From [`src/widget/empty_state.zig`](../../src/widget/empty_state.zig).

```zig
pub const EmptyState = struct {
    icon: []const u8 = "",
    title: []const u8 = "",
    message: Content = .{ .text = "" },
    /// Label of a button, or empty for none.
    action: []const u8 = "",
    focused: bool = false,
    icon_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    message_style: Style = Style.default.withDim(),
    button_style: Style = .{},
    focused_style: Style = Style.default.withReverse(),

    /// Returns whether Enter or Space pressed the button.
    pub fn handleKey(self: EmptyState, key: Key) bool;

    /// Returns whether a left press hit the button.
    pub fn handleMouse(self: EmptyState, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EmptyState, area: Rect, buf: *Buffer) void;
};
```
