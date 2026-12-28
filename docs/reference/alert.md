# Alert

`Alert`: a message within the page, with a level, and a key to dismiss it.

![Alert](../screenshots/alert.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAlert(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 34, 4), zui.Alert{
        .title = "The kitchen closes soon",
        .message = .{ .text = "Last orders are at 21:30." },
        .level = .warning,
        .dismissible = true,
    });
}
```

## Reference

From [`src/widget/alert.zig`](../../src/widget/alert.zig).

```zig
pub const Alert = struct {
    title: []const u8 = "",
    message: Content = .{ .text = "" },
    level: Level = .info,
    /// Whether it can be dismissed. `open` is then false.
    dismissible: bool = false,
    is_open: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    /// Drawn over the color of the level.
    border_style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},

    /// Rows it needs at this width. None once dismissed.
    pub fn height(self: Alert, width: u16) u16;

    /// Escape, or Enter, dismisses it while focused. Returns whether the key
    /// was consumed.
    pub fn handleKey(self: *Alert, key: Key) bool;

    /// A left press on the × dismisses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Alert, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Alert, area: Rect, buf: *Buffer) void;
};
```
