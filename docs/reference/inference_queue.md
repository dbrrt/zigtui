# InferenceQueue

`InferenceQueue`: pending generation requests table displaying priority tier,
prompt token length, client tag, and queue wait duration.

![InferenceQueue](../screenshots/inference_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawInferenceQueue(s: *Stage) !void {
    try s.widget(zui.ai.InferenceQueue{
        .title = "Inference Queue",
        .selected = 0,
        .requests = &.{
            .{ .id = "req-84a", .tier = .realtime, .prompt_tokens = 2400, .wait_ms = 1420, .client = "sommelier" },
            .{ .id = "req-84b", .tier = .realtime, .prompt_tokens = 1180, .wait_ms = 640, .client = "line-cook" },
            .{ .id = "req-84c", .tier = .batch, .prompt_tokens = 8192, .wait_ms = 390, .client = "menu-i18n" },
            .{ .id = "req-84d", .tier = .background, .prompt_tokens = 1520, .wait_ms = 95, .client = "tagger" },
        },
    });
}
```

## Reference

From [`src/widget/inference_queue.zig`](../../src/widget/inference_queue.zig).

```zig
pub const InferenceQueue = struct {
    title: []const u8 = "Inference Queue",
    requests: []const InferenceRequest = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No pending inference requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    realtime_danger_style: Style = Style.default.withFg(.red).withBold(),
    batch_info_style: Style = Style.default.withFg(.cyan),
    bg_muted_style: Style = Style.default.withDim(),
    wait_warning_style: Style = Style.default.withFg(.yellow),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalPromptTokens(self: InferenceQueue) u64;

    pub fn maxWaitMs(self: InferenceQueue) u32;

    pub fn tierBadge(t: PriorityTier) []const u8;

    pub fn handleKey(self: *InferenceQueue, key: Key) bool;

    pub fn handleMouse(self: *InferenceQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: InferenceQueue, area: Rect, buf: *Buffer) void;
};

pub const PriorityTier = enum {
    realtime,
    batch,
    background,
};

pub const InferenceRequest = struct {
    id: []const u8,
    tier: PriorityTier = .realtime,
    prompt_tokens: u32 = 0,
    wait_ms: u32 = 0,
    client: []const u8 = "",
};
```
