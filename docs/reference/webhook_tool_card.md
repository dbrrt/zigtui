# WebhookToolCard

`WebhookToolCard`: outbound HTTP tool-call card displaying method badge,
endpoint URL, HTTP status code, latency, redacted headers, and body preview.

![WebhookToolCard](../screenshots/webhook_tool_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWebhookToolCard(s: *Stage) !void {
    try s.widget(zui.ai.WebhookToolCard{
        .title = "Supplier Webhook",
        .method = .post,
        .url = "https://orders.dairy-coop.example/v2/reserve",
        .status_code = 201,
        .latency_ms = 184,
        .selected = 0,
        .headers = &.{
            .{ .name = "Authorization", .value = "Bearer sk-live-8842", .redacted = true },
            .{ .name = "Content-Type", .value = "application/json" },
        },
        .body_preview = "{\"lot\":\"butter-25kg\",\"status\":\"reserved\"}",
    });
}
```

## Reference

From [`src/widget/webhook_tool_card.zig`](../../src/widget/webhook_tool_card.zig).

```zig
pub const WebhookToolCard = struct {
    title: []const u8 = "Webhook Tool",
    method: HttpMethod = .post,
    url: []const u8 = "https://api.example.com/v1/hook",
    status_code: u16 = 200,
    latency_ms: u32 = 0,
    headers: []const WebhookHeader = &.{},
    body_preview: []const u8 = "",
    reveal_redacted: bool = false,
    selected: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    method_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    redirect_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    redact_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn methodName(m: HttpMethod) []const u8;

    pub fn handleKey(self: *WebhookToolCard, key: Key) bool;

    pub fn handleMouse(self: *WebhookToolCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WebhookToolCard, area: Rect, buf: *Buffer) void;
};

pub const HttpMethod = enum {
    get,
    post,
    put,
    patch,
    delete,
};

pub const WebhookHeader = struct {
    name: []const u8,
    value: []const u8,
    redacted: bool = false,
};
```
