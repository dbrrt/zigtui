# MessageStream

`MessageStream`: what goes back and forth over an open connection, such as
a WebSocket, following the newest.

![MessageStream](../screenshots/message_stream.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMessageStream(s: *Stage) !void {
    try s.widget(zui.net.MessageStream{
        .messages = &.{
            .{ .time = "19:20:01", .direction = .event, .payload = "connected to kitchen/live" },
            .{ .time = "19:20:01", .direction = .sent, .payload = "{\"listen\":\"orders\"}" },
            .{ .time = "19:20:02", .payload = "{\"order\":214,\"state\":\"cooking\"}" },
            .{ .time = "19:20:09", .payload = "", .binary = true, .bytes = 48_200 },
            .{ .time = "19:20:14", .payload = "{\"order\":214,\"state\":\"ready\"}" },
            .{ .time = "19:20:15", .direction = .sent, .payload = "{\"served\":214}" },
        },
    });
}
```

## Reference

From [`src/widget/message_stream.zig`](../../src/widget/message_stream.zig).

```zig
pub const MessageStream = struct {
    /// The oldest first.
    messages: []const StreamMessage = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Stays at the end. Moving up turns it off, and End turns it on.
    follow: bool = true,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    sent_style: Style = Style.default.withFg(.blue),
    received_style: Style = Style.default.withFg(.green),
    event_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *MessageStream) ?usize;

    /// Enter opens a message.
    pub fn handleKey(self: *MessageStream, key: Key, area: Rect) bool;

    /// A double click opens a message, and the wheel scrolls.
    pub fn handleMouse(self: *MessageStream, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MessageStream, area: Rect, buf: *Buffer) void;
};

pub const StreamMessage = struct {
    direction: enum { sent, received, event } = .received,
    /// Drawn on one line. For an event, what happened.
    payload: []const u8 = "",
    time: []const u8 = "",
    /// Null for the length of `payload`.
    bytes: ?u64 = null,
    binary: bool = false,
};
```
