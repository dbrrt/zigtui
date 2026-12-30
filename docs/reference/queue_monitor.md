# QueueMonitor

`QueueMonitor`: queues with what comes in, what waits and what goes out,
and how long the rest takes.

![QueueMonitor](../screenshots/queue_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQueueMonitor(s: *Stage) !void {
    try s.widget(zui.ops.QueueMonitor{
        .selected = 1,
        .queues = &.{
            .{ .name = "orders", .waiting = 38, .in_rate = 4.2, .out_rate = 5.1, .consumers = 6 },
            .{ .name = "receipts", .waiting = 12_400, .in_rate = 48, .out_rate = 31, .consumers = 2, .dead = 17 },
            .{ .name = "reviews", .in_rate = 0.4, .out_rate = 0.4, .consumers = 1 },
            .{ .name = "newsletter", .waiting = 860 },
        },
    });
}
```

## Reference

From [`src/widget/queue_monitor.zig`](../../src/widget/queue_monitor.zig).

```zig
pub const QueueMonitor = struct {
    queues: []const QueueStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    shrinking_style: Style = Style.default.withFg(.green),
    growing_style: Style = Style.default.withFg(.yellow),
    stuck_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Trend = enum { steady, shrinking, growing, stuck };

    /// It is stuck when things wait and none go out.
    pub fn trend(queue: QueueStat) Trend;

    /// Milliseconds until it is empty, or null when it never is.
    pub fn drainMs(queue: QueueStat) ?u64;

    /// The arrow and paging keys move, and Enter opens a queue.
    pub fn handleKey(self: *QueueMonitor, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *QueueMonitor, event: MouseEvent, area: Rect) bool;

    /// The queue to show, once.
    pub fn takeOpened(self: *QueueMonitor) ?usize;

    pub fn render(self: QueueMonitor, area: Rect, buf: *Buffer) void;
};

pub const QueueStat = struct {
    name: []const u8,
    waiting: u64 = 0,
    /// Per second.
    in_rate: f64 = 0,
    out_rate: f64 = 0,
    consumers: u32 = 0,
    /// Those that failed too often.
    dead: u64 = 0,
};
```
