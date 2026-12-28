# Toast

`Toast`: short messages stacked in a corner, which go away by themselves.

```zig
self.toast.push(.success, "Order sent");   // copies the text
.tick => self.toast.advance(100),          // milliseconds since the last
self.toast.render(frame.area, frame.buffer);  // last, over the rest
```

![Toast](../screenshots/toast.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToast(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine" });
    const toast = try s.keep(@as(zui.Toast, .{}));
    if (s.first) {
        toast.push(.success, "Order sent");
        toast.push(.danger, "No more noodles");
    }
    try s.show(toast, s.area);
}
```

## Reference

From [`src/widget/toast.zig`](../../src/widget/toast.zig).

```zig
pub const Toast = struct {
    items: [max_items]Item = undefined,
    len: usize = 0,
    corner: enum { top_left, top_right, bottom_left, bottom_right } = .bottom_right,
    /// How long a message stays, 0 for until it is dismissed.
    duration_ms: u32 = 4000,
    max_width: u16 = 40,
    style: Style = .{},

    /// One more pushes the oldest out.
    pub const max_items = 5;

    /// Bytes of a message. The rest is cut.
    pub const max_message = 200;

    pub const Item = struct {
        level: Level,
        /// Milliseconds it has left, or null for no limit.
        left_ms: ?u32,
        bytes: [max_message]u8,
        len: usize,

        pub fn message(self: *const Item) []const u8;
    };

    pub fn push(self: *Toast, level: Level, message: []const u8) void;

    /// Takes away the message at `index`, the oldest being 0.
    pub fn dismiss(self: *Toast, index: usize) void;

    /// Lets time pass, and drops the messages whose time is up. Returns
    /// whether there are any left.
    pub fn advance(self: *Toast, elapsed_ms: u32) bool;

    /// The area of the message at `index`. The newest is next to the
    /// corner. Empty when there is no room.
    pub fn itemArea(self: *const Toast, index: usize, screen: Rect) Rect;

    /// A left press on a message dismisses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Toast, event: MouseEvent, screen: Rect) bool;

    /// Draws into a corner of `area`, which is usually the whole screen.
    pub fn render(self: Toast, area: Rect, buf: *Buffer) void;
};
```
