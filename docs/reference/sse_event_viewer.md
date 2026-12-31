# SseEventViewer

`SseEventViewer`: Server-Sent Events (`text/event-stream`) inspector decoding
`event:`, `id:`, `retry:` headers and inline JSON `data:` payload previews.

![SseEventViewer](../screenshots/sse_event_viewer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSseEventViewer(s: *Stage) !void {
    try s.widget(zui.net.SseEventViewer{
        .endpoint_title = "SSE: /v1/kds/tickets/stream",
        .events = &.{
            .{ .event_id = "901", .event_type = "ticket.fire", .data_preview = "{\"table\":12,\"course\":\"duck\"}", .retry_ms = 3000 },
            .{ .event_id = "902", .event_type = "pass.ready", .data_preview = "{\"table\":4,\"garnish\":\"truffle\"}", .retry_ms = 0 },
            .{ .event_id = "903", .event_type = "oven.fault", .data_preview = "{\"deck\":2,\"tempC\":312}", .retry_ms = 5000, .is_error = true },
        },
    });
}
```

## Reference

From [`src/widget/sse_event_viewer.zig`](../../src/widget/sse_event_viewer.zig).

```zig
pub const SseEventViewer = struct {
    endpoint_title: []const u8 = "SSE: /v1/kds/tickets/events",
    events: []const SseFrameEntry = &.{},
    selected: usize = 0,
    expand_requested: ?usize = null,
    show_ids: bool = true,
    show_retry: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SSE frames received",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    event_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    id_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn errorFrameCount(self: SseEventViewer) usize;

    pub fn takeExpand(self: *SseEventViewer) ?usize;

    pub fn handleKey(self: *SseEventViewer, key: Key) bool;

    pub fn handleMouse(self: *SseEventViewer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SseEventViewer, area: Rect, buf: *Buffer) void;
};

pub const SseFrameEntry = struct {
    event_id: []const u8,
    event_type: []const u8 = "message",
    data_preview: []const u8,
    retry_ms: u32 = 0,
    is_error: bool = false,
};
```
