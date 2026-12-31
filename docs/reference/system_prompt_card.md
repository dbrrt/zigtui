# SystemPromptCard

`SystemPromptCard`: collapsible system-instruction card displaying role tags,
token count, content hash, and a quick-lock toggle.

![SystemPromptCard](../screenshots/system_prompt_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSystemPromptCard(s: *Stage) !void {
    try s.widget(zui.ai.SystemPromptCard{
        .title = "Executive Pastry System",
        .role_tags = &.{ "chef", "metric", "allergens" },
        .token_count = 412,
        .hash = "9f3b41c",
        .locked = true,
        .selected = 0,
        .lines = &.{
            "You are an executive pastry chef and food scientist.",
            "Give all weights in grams and temperatures in Celsius.",
            "Always flag gluten, dairy, egg, and tree-nut allergens.",
        },
    });
}
```

## Reference

From [`src/widget/system_prompt_card.zig`](../../src/widget/system_prompt_card.zig).

```zig
pub const SystemPromptCard = struct {
    title: []const u8 = "System Prompt",
    role_tags: []const []const u8 = &.{},
    token_count: u32 = 0,
    hash: []const u8 = "0000000",
    lines: []const []const u8 = &.{},
    collapsed: bool = false,
    locked: bool = false,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No system instructions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    lock_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unlock_success_style: Style = Style.default.withFg(.green),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *SystemPromptCard, key: Key) bool;

    pub fn handleMouse(self: *SystemPromptCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SystemPromptCard, area: Rect, buf: *Buffer) void;
};
```
