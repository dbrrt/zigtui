# LoraAdapterList

`LoraAdapterList`: hot-swappable LoRA adapters table displaying base model,
rank `r`, scaling `alpha`, resident VRAM footprint, and active toggles.

![LoraAdapterList](../screenshots/lora_adapter_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLoraAdapterList(s: *Stage) !void {
    try s.widget(zui.ai.LoraAdapterList{
        .title = "LoRA Adapters",
        .selected = 0,
        .adapters = &.{
            .{ .name = "french-pastry-v3", .base_model = "llama3-8b", .rank = 32, .alpha = 64, .vram_mb = 164, .active = true },
            .{ .name = "sommelier-notes", .base_model = "llama3-8b", .rank = 16, .alpha = 32, .vram_mb = 82, .active = true },
            .{ .name = "sourdough-crumb", .base_model = "qwen2-7b", .rank = 16, .alpha = 32, .vram_mb = 78, .active = false },
            .{ .name = "allergen-strict", .base_model = "qwen2-7b", .rank = 8, .alpha = 16, .vram_mb = 44, .active = false },
        },
    });
}
```

## Reference

From [`src/widget/lora_adapter_list.zig`](../../src/widget/lora_adapter_list.zig).

```zig
pub const LoraAdapterList = struct {
    title: []const u8 = "LoRA Adapters",
    adapters: []const LoraAdapter = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No LoRA adapters loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    inactive_muted_style: Style = Style.default.withDim(),
    rank_accent_style: Style = Style.default.withFg(.magenta),
    base_info_style: Style = Style.default.withFg(.cyan),
    vram_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: LoraAdapterList) usize;

    pub fn activeVramMb(self: LoraAdapterList) u64;

    pub fn takeToggle(self: *LoraAdapterList) ?usize;

    pub fn handleKey(self: *LoraAdapterList, key: Key) bool;

    pub fn handleMouse(self: *LoraAdapterList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LoraAdapterList, area: Rect, buf: *Buffer) void;
};

pub const LoraAdapter = struct {
    name: []const u8,
    base_model: []const u8 = "llama-3-8b",
    rank: u16 = 16,
    alpha: u16 = 32,
    vram_mb: u32 = 0,
    active: bool = false,
};
```
