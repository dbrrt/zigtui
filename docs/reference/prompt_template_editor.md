# PromptTemplateEditor

`PromptTemplateEditor`: inspect a prompt template with `{{variable}}`
placeholders highlighted and bound or missing values listed underneath.

![PromptTemplateEditor](../screenshots/prompt_template_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPromptTemplateEditor(s: *Stage) !void {
    try s.widget(zui.ai.PromptTemplateEditor{
        .focused = true,
        .template = "Review {{file}} for {{focus}} issues.\nReply with a patch in {{tone}} tone.",
        .vars = &.{
            .{ .name = "file", .value = "src/orders.zig" },
            .{ .name = "focus", .value = "late dispatch" },
            .{ .name = "tone", .value = "" },
        },
    });
}
```

## Reference

From [`src/widget/prompt_template_editor.zig`](../../src/widget/prompt_template_editor.zig).

```zig
pub const PromptTemplateEditor = struct {
    title: []const u8 = "Prompt template",
    template: []const u8 = "",
    vars: []const TemplateVar = &.{},
    selected: usize = 0,
    var_offset: usize = 0,
    /// First visible line of `template`.
    scroll: usize = 0,
    show_vars: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    slot_style: Style = Style.default.withFg(.cyan).withBold(),
    missing_style: Style = Style.default.withFg(.yellow).withUnderline(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Number of required variables whose `value` is empty.
    pub fn missingCount(self: PromptTemplateEditor) usize;

    /// Up/Down move through `vars` (or scroll the template when `vars` is
    /// hidden/empty); PageUp/PageDown scroll the template.
    pub fn handleKey(self: *PromptTemplateEditor, key: Key, area: Rect) bool;

    /// Clicking a variable selects it; the wheel scrolls whichever pane the
    /// pointer is over.
    pub fn handleMouse(self: *PromptTemplateEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PromptTemplateEditor, area: Rect, buf: *Buffer) void;
};

pub const TemplateVar = struct {
    name: []const u8,
    value: []const u8 = "",
    required: bool = true,
};
```
