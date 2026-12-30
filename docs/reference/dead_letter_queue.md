# DeadLetterQueue

`DeadLetterQueue`: failed queue messages with retry counts, error reasons,
age, and replay or purge requests.

![DeadLetterQueue](../screenshots/dead_letter_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDeadLetterQueue(s: *Stage) !void {
    try s.widget(zui.db.DeadLetterQueue{
        .selected = 0,
        .items = &.{
            .{ .id = "msg-401", .queue = "receipts", .reason = "thermal paper out", .retries = 5, .age_ms = 180_000 },
            .{ .id = "msg-408", .queue = "kitchen-kds", .reason = "station timeout", .retries = 4, .age_ms = 95_000 },
            .{ .id = "msg-412", .queue = "webhooks", .reason = "HTTP 502 upstream", .retries = 6, .age_ms = 42_000 },
        },
    });
}
```

## Reference

From [`src/widget/dead_letter_queue.zig`](../../src/widget/dead_letter_queue.zig).

```zig
pub const DeadLetterQueue = struct {
    items: []const DeadLetter = &.{},
    show_header: bool = true,
    show_queue: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "Dead-letter queue is empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: DeadLetterAction, index: usize };

    /// Pending `.inspect`, `.replay`, or `.purge` request, once.
    pub fn takeRequest(self: *DeadLetterQueue) ?Request;

    /// `r` replays, `x`/Delete purges, and Enter inspects the selected message.
    pub fn handleKey(self: *DeadLetterQueue, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *DeadLetterQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DeadLetterQueue, area: Rect, buf: *Buffer) void;
};

pub const DeadLetterAction = enum { inspect, replay, purge };

pub const DeadLetter = struct {
    id: []const u8,
    queue: []const u8 = "",
    reason: []const u8 = "",
    retries: u16 = 0,
    age_ms: u64 = 0,
};
```
