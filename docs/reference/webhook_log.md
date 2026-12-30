# WebhookLog

`WebhookLog`: outbound webhook deliveries with HTTP status, event name,
retry count, latency, and `r` to replay a delivery.

![WebhookLog](../screenshots/webhook_log.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWebhookLog(s: *Stage) !void {
    try s.widget(zui.net.WebhookLog{
        .selected = 1,
        .deliveries = &.{
            .{ .event = "order.paid", .target = "pos.kitchen.example/hooks", .status = 200, .duration_ms = 68 },
            .{ .event = "table.booked", .target = "crm.kitchen.example/hooks", .status = 502, .attempt = 3, .duration_ms = 1_400 },
            .{ .event = "pantry.low", .target = "supplier.example/reorder", .status = 429, .attempt = 2, .duration_ms = 210 },
            .{ .event = "shift.closed", .target = "payroll.example/events", .status = 0, .attempt = 4 },
        },
    });
}
```

## Reference

From [`src/widget/webhook_log.zig`](../../src/widget/webhook_log.zig).

```zig
pub const WebhookLog = struct {
    deliveries: []const WebhookDelivery = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No webhook deliveries",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    event_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, replay: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *WebhookLog) ?Request;

    /// Enter inspects the payload and response, and `r` replays the delivery.
    pub fn handleKey(self: *WebhookLog, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *WebhookLog, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WebhookLog, area: Rect, buf: *Buffer) void;
};

pub const WebhookDelivery = struct {
    event: []const u8,
    target: []const u8 = "",
    /// HTTP status code, or `0` when the connection timed out or failed.
    status: u16 = 200,
    attempt: u8 = 1,
    duration_ms: u64 = 0,
};
```
