# ModelSelector

`ModelSelector`: pick a language model with its provider, context size,
capabilities and cost tier in view.

![ModelSelector](../screenshots/model_selector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawModelSelector(s: *Stage) !void {
    try s.widget(zui.ai.ModelSelector{
        .focused = true,
        .current = 0,
        .selected = 1,
        .models = &.{
            .{ .name = "claude-sonnet-4", .provider = "anthropic", .context_tokens = 200_000, .thinking = true, .tools = true, .vision = true, .cost = "$$" },
            .{ .name = "claude-opus-4", .provider = "anthropic", .context_tokens = 200_000, .thinking = true, .tools = true, .vision = true, .cost = "$$$" },
            .{ .name = "gpt-4.1-mini", .provider = "openai", .context_tokens = 128_000, .tools = true, .vision = true, .cost = "$" },
            .{ .name = "qwen3-coder", .provider = "local", .context_tokens = 64_000, .thinking = true, .tools = true, .cost = "free" },
        },
    });
}
```

## Reference

From [`src/widget/model_selector.zig`](../../src/widget/model_selector.zig).

```zig
pub const ModelSelector = struct {
    title: []const u8 = "Model",
    models: []const ModelOption = &.{},
    /// Model currently in use (`●`).
    current: usize = 0,
    /// Highlighted row.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the newly chosen model index, once.
    pub fn takeChosen(self: *ModelSelector) ?usize;

    /// Arrow/page keys move the cursor; Enter and Space activate the model.
    pub fn handleKey(self: *ModelSelector, key: Key, area: Rect) bool;

    /// A left press chooses a model; the wheel scrolls.
    pub fn handleMouse(self: *ModelSelector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ModelSelector, area: Rect, buf: *Buffer) void;
};

pub const ModelOption = struct {
    name: []const u8,
    provider: []const u8 = "",
    context_tokens: u64 = 0,
    thinking: bool = false,
    tools: bool = false,
    vision: bool = false,
    /// Short cost label such as `"$"` or `"$$$"`.
    cost: []const u8 = "",
};
```
