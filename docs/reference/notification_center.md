# NotificationCenter

`NotificationCenter`: messages that stay until they are read, next to
`Toast`, whose messages go away.

```zig
self.center.push(.danger, "Backup failed", .{ .at = now, .action = "Retry", .id = 3 });
if (self.center.takeAction()) |id| ...
```

![NotificationCenter](../screenshots/notification_center.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNotificationCenter(s: *Stage) !void {
    const center = try s.keep(@as(zui.NotificationCenter, .{ .now = 10_000, .focused = true }));
    if (s.first) {
        center.push(.info, "New menu from Monday", .{ .at = 1000 });
        center.push(.success, "Backup done", .{ .at = 6000 });
        center.push(.danger, "Kitchen printer has no paper", .{ .at = 9500, .action = "Retry" });
        center.items[1].read = true;
        center.items[2].read = true;
        center.selected = 0;
    }
    try s.show(center, s.area);
}
```

## Reference

From [`src/widget/notification_center.zig`](../../src/widget/notification_center.zig).

```zig
pub const NotificationCenter = struct {
    /// The newest first.
    items: [max_items]Item = undefined,
    len: usize = 0,
    selected: usize = 0,
    /// First visible message.
    offset: usize = 0,
    focused: bool = false,
    /// The current time in seconds, for the age of messages.
    now: i64 = 0,
    empty_text: []const u8 = "Nothing new",
    action: ?usize = null,
    style: Style = .{},
    unread_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    time_style: Style = Style.default.withDim(),
    accent_style: Style = Style.default.withFg(.blue),

    /// One more pushes the oldest out.
    pub const max_items = 50;

    /// Bytes of a message. The rest is cut.
    pub const max_message = 200;

    pub const Item = struct {
        level: Level,
        read: bool,
        at: i64,
        action: []const u8,
        id: usize,
        bytes: [max_message]u8,
        len: usize,

        pub fn message(self: *const Item) []const u8;
    };

    pub const PushOptions = struct {
        /// When it happened, in seconds.
        at: i64 = 0,
        /// What Enter does, such as "Retry". Must stay valid.
        action: []const u8 = "",
        /// What `takeAction` returns.
        id: usize = 0,
    };

    /// Copies the message.
    pub fn push(self: *NotificationCenter, level: Level, message: []const u8, options: PushOptions) void;

    pub fn unreadCount(self: *const NotificationCenter) usize;

    pub fn markAllRead(self: *NotificationCenter) void;

    pub fn remove(self: *NotificationCenter, index: usize) void;

    /// The `id` of the message whose action was asked for, once.
    pub fn takeAction(self: *NotificationCenter) ?usize;

    /// Up, Down and paging move. Enter marks as read and asks for the
    /// action, r turns read on and off, a marks all as read, and Delete or x
    /// removes. Returns whether the key was consumed.
    pub fn handleKey(self: *NotificationCenter, key: Key, area: Rect) bool;

    /// A left press selects and marks as read, one on the action asks for
    /// it, and the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *NotificationCenter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NotificationCenter, area: Rect, buf: *Buffer) void;
};
```
