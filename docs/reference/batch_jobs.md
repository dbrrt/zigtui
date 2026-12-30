# BatchJobs

`BatchJobs`: asynchronous batch inference runs with completion bar, failure
count, and keys to inspect, retry, or cancel a batch.

![BatchJobs](../screenshots/batch_jobs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBatchJobs(s: *Stage) !void {
    try s.widget(zui.ai.BatchJobs{
        .selected = 0,
        .jobs = &.{
            .{ .name = "menu-translations", .model = "sonnet", .state = .running, .done = 1_420, .total = 2_000 },
            .{ .name = "allergen-audit", .model = "opus", .state = .completed, .done = 850, .total = 850 },
            .{ .name = "review-sentiment", .model = "haiku", .state = .failed, .done = 3_100, .failed = 24, .total = 5_000 },
            .{ .name = "photo-captions", .model = "sonnet", .state = .cancelled, .done = 180, .total = 600 },
        },
    });
}
```

## Reference

From [`src/widget/batch_jobs.zig`](../../src/widget/batch_jobs.zig).

```zig
pub const BatchJobs = struct {
    jobs: []const BatchJob = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No batch jobs",
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.cyan),
    ok_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, cancel: usize, retry: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *BatchJobs) ?Request;

    /// Enter inspects a job, `c` cancels a running one, and `r` retries a
    /// failed or cancelled one.
    pub fn handleKey(self: *BatchJobs, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *BatchJobs, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BatchJobs, area: Rect, buf: *Buffer) void;
};

pub const BatchJob = struct {
    name: []const u8,
    model: []const u8 = "",
    state: enum { running, completed, failed, cancelled } = .running,
    done: u64 = 0,
    failed: u64 = 0,
    total: u64 = 0,
};
```
