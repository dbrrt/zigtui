# PromptComposer

`PromptComposer`: a box to write to an agent in. It grows with the text
and brings back what was sent before.

```zig
if (try self.composer.handleKey(key, area)) {
    if (self.composer.takeSent()) |prompt| try self.ask(prompt);
    if (self.composer.takeInterrupt()) self.stop();
}
```

Give it the rows that `height` says, asked for before each frame.

![PromptComposer](../screenshots/prompt_composer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPromptComposer(s: *Stage) !void {
    const composer = try s.once(@as(zui.ai.PromptComposer, .init(s.arena)));
    if (s.first) {
        composer.note = .{ .text = "large model" };
        composer.hint = .{ .text = "⏎ send" };
        try composer.remember("Which orders are late?");
        try composer.paste("Add a test for late orders,\nthen run all of them");
    }
    try s.show(composer, s.at(0, 0, s.area.width, composer.height(s.area.width)));
}
```

## Reference

From [`src/widget/prompt_composer.zig`](../../src/widget/prompt_composer.zig).

```zig
pub const PromptComposer = struct {
    input: TextArea,
    /// What was sent, the oldest first.
    history: std.ArrayList([]const u8) = .empty,
    /// The one of those that is in the box.
    recalled: ?usize = null,
    /// What was in the box before.
    draft: std.ArrayList(u8) = .empty,
    sent: bool = false,
    interrupted: bool = false,
    /// The agent is at work. Escape then asks to stop it. Sending goes on
    /// working, for the app to queue.
    busy: bool = false,
    focused: bool = true,
    /// Rows of text it grows to.
    max_rows: u16 = 8,
    /// On the lower edge, such as the model at the left and keys at the right.
    note: Content = .{ .text = "" },
    hint: Content = .{ .text = "" },
    /// Advanced by `tick`.
    counter: usize = 0,
    borders: BorderSet = .rounded,
    symbol: []const u8 = "❯",
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withFg(.blue),
    symbol_style: Style = Style.default.withBold(),
    note_style: Style = Style.default.withDim(),

    /// Prompts it remembers.
    pub const max_history = 100;

    pub fn init(allocator: std.mem.Allocator) PromptComposer;

    pub fn deinit(self: *PromptComposer) void;

    pub fn text(self: *const PromptComposer) []const u8;

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *PromptComposer) void;

    /// The prompt to send, once. It is valid until the next one is sent.
    pub fn takeSent(self: *PromptComposer) ?[]const u8;

    /// Whether the user asked to stop the agent, once.
    pub fn takeInterrupt(self: *PromptComposer) bool;

    /// Adds a prompt to those that Up brings back, such as one from the last
    /// time the app ran.
    pub fn remember(self: *PromptComposer, prompt: []const u8) !void;

    /// Rows it takes at this width, with its border.
    pub fn height(self: *PromptComposer, width: u16) u16;

    /// Enter sends, and Alt+Enter or Shift+Enter starts a new line. Up on the
    /// first row and Down on the last go through what was sent. Other keys
    /// edit. Returns whether the key was consumed.
    pub fn handleKey(self: *PromptComposer, key: Key, area: Rect) !bool;

    /// Inserts text from a `.paste` event.
    pub fn paste(self: *PromptComposer, pasted: []const u8) !void;

    /// The mouse moves the cursor, selects and scrolls. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *PromptComposer, event: MouseEvent, area: Rect) bool;

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const PromptComposer, area: Rect) ?geometry.Position;

    pub fn render(self: PromptComposer, area: Rect, buf: *Buffer) void;
};
```
