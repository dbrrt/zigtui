# ChatView

`ChatView`: a conversation in bubbles, with a place to write below.

```zig
if (try self.chat.handleKey(key, area)) {
    if (self.chat.takeSent()) |message| {
        try self.send(message);
        self.composer.clear();
    }
}
```

For text that arrives in pieces, make the last message longer. The view
stays at the end unless the reader has scrolled up.

![ChatView](../screenshots/chat_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChatView(s: *Stage) !void {
    const composer = try s.once(@as(zui.TextArea, .init(s.arena)));
    if (s.first) composer.placeholder = "Write a message";
    try s.widget(zui.ChatView{ .messages = &.{
        .{ .author = "Kim", .note = "12:04", .text = "Is the ramen for table 7 ready?" },
        .{ .author = "Noor", .note = "12:05", .text = "Two more minutes", .own = true },
        .{ .author = "Kim", .text = "Great, they are", .streaming = true },
    }, .composer = composer, .focused = true });
}
```

## Reference

From [`src/widget/chat_view.zig`](../../src/widget/chat_view.zig).

```zig
pub const ChatView = struct {
    messages: []const ChatMessage,
    /// Where new messages are written, owned by the caller. Without one the
    /// view is for reading only.
    composer: ?*TextArea = null,
    /// First visible row, or null to follow the end.
    at: ?usize = null,
    focused: bool = false,
    sent: bool = false,
    max_bubble_width: u16 = 60,
    /// Rows the composer grows to.
    max_composer_height: u16 = 5,
    style: Style = .{},
    own_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    own_border_style: Style = Style.default.withFg(.blue),
    focused_style: Style = Style.default.withFg(.blue),
    streaming_symbol: []const u8 = "▌",

    /// The text to send, once. It points into the composer, so clear that
    /// after using it.
    pub fn takeSent(self: *ChatView) ?[]const u8;

    /// Enter sends and Alt+Enter starts a new line. PageUp and PageDown
    /// scroll. Other keys are for the composer. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *ChatView, key: Key, area: Rect) !bool;

    /// The wheel scrolls, and the composer gets what is on it. Returns
    /// whether the event was consumed.
    pub fn handleMouse(self: *ChatView, event: MouseEvent, area: Rect) bool;

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const ChatView, area: Rect) ?geometry.Position;

    pub fn render(self: ChatView, area: Rect, buf: *Buffer) void;
};

pub const ChatMessage = struct {
    author: []const u8 = "",
    text: []const u8,
    /// Written here, so shown at the right.
    own: bool = false,
    /// Such as the time.
    note: []const u8 = "",
    /// Still being written. Shows a mark at the end.
    streaming: bool = false,
};
```
