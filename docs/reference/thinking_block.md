# ThinkingBlock

`ThinkingBlock`: a model's chain of thought, folded to one row or open
beside a vertical rule.

While `thinking` is true, a spinner turns and new lines scroll into view.

![ThinkingBlock](../screenshots/thinking_block.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawThinkingBlock(s: *Stage) !void {
    try s.widget(zui.ai.ThinkingBlock{
        .content = "Check table 7 and table 9 timestamps.\nTable 9 has no payment event yet,\nso kitchen dispatch held the broth.",
        .tokens = 380,
        .elapsed_ms = 1400,
        .expanded = true,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/thinking_block.zig`](../../src/widget/thinking_block.zig).

```zig
pub const ThinkingBlock = struct {
    /// The reasoning text so far.
    content: []const u8 = "",
    /// Overrides `"Thinking…"` and `"Thought"`.
    label: []const u8 = "",
    thinking: bool = false,
    tokens: ?u64 = null,
    elapsed_ms: ?u64 = null,
    expanded: bool = false,
    focused: bool = false,
    /// Most rows of reasoning shown at once when open.
    max_rows: u16 = 6,
    /// First visible wrapped row when open. Null is the end while `thinking`,
    /// and the start after it.
    scroll: ?usize = null,
    /// Advanced by `tick`.
    counter: usize = 0,
    style: Style = .{},
    title_style: Style = Style.default.withItalic(),
    meta_style: Style = Style.default.withDim(),
    quote_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    done_symbol: []const u8 = "✦",
    expanded_symbol: []const u8 = "▾",
    collapsed_symbol: []const u8 = "▸",

    /// Advances the spinner while `thinking` is true.
    pub fn tick(self: *ThinkingBlock) void;

    /// Rows it takes at `width`.
    pub fn height(self: ThinkingBlock, width: u16) u16;

    /// Enter and Space toggle, Right opens, Left closes, and Up/Down/Page keys
    /// scroll the reasoning when open. Returns whether the key was consumed.
    pub fn handleKey(self: *ThinkingBlock, key: Key, area: Rect) bool;

    /// A left press on the header toggles, and the wheel scrolls when open.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *ThinkingBlock, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ThinkingBlock, area: Rect, buf: *Buffer) void;
};
```
