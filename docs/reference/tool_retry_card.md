# ToolRetryCard

`ToolRetryCard`: failed-tool recovery card displaying the error message,
exponential backoff timer, mutated arguments diff, and manual retry toggle.

![ToolRetryCard](../screenshots/tool_retry_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToolRetryCard(s: *Stage) !void {
    try s.widget(zui.ai.ToolRetryCard{
        .title = "Tool Retry",
        .tool_name = "fetch_fishmonger_quote",
        .error_text = "HTTP 429 rate_limit_exceeded",
        .original_args = "{\"sku\":\"turbot-kg\",\"timeout\":500}",
        .mutated_args = "{\"sku\":\"turbot-kg\",\"timeout\":2500}",
        .attempt = 2,
        .max_attempts = 3,
        .backoff_ms = 2000,
        .strategy = .mutated_args,
    });
}
```

## Reference

From [`src/widget/tool_retry_card.zig`](../../src/widget/tool_retry_card.zig).

```zig
pub const ToolRetryCard = struct {
    title: []const u8 = "Tool Recovery",
    tool_name: []const u8 = "tool_call",
    error_text: []const u8 = "timeout",
    original_args: []const u8 = "{}",
    mutated_args: []const u8 = "{}",
    attempt: u8 = 1,
    max_attempts: u8 = 3,
    backoff_ms: u32 = 1000,
    strategy: RetryStrategy = .backoff,
    retry_requested: bool = false,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    backoff_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    mutate_accent_style: Style = Style.default.withFg(.cyan),
    retry_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn strategyLabel(st: RetryStrategy) []const u8;

    pub fn handleKey(self: *ToolRetryCard, key: Key) bool;

    pub fn handleMouse(self: *ToolRetryCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ToolRetryCard, area: Rect, buf: *Buffer) void;
};

pub const RetryStrategy = enum {
    backoff,
    mutated_args,
    fallback_tool,
    aborted,
};
```
