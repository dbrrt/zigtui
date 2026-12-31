# AsyncTaskTree

`AsyncTaskTree`: cooperative async tasks and futures tree showing poll
count, awaited resource, wake source, and task age.

![AsyncTaskTree](../screenshots/async_task_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAsyncTaskTree(s: *Stage) !void {
    try s.widget(zui.dev.AsyncTaskTree{
        .title = "Async Tasks",
        .tasks = &.{
            .{ .task_id = 1, .future_name = "serveTasting", .depth = 0, .polls = 18, .awaited_on = "joinAll", .wake_source = "kqueue", .age_ms = 84 },
            .{ .task_id = 2, .future_name = "simmerJus", .depth = 1, .polls = 11, .awaited_on = "timer", .wake_source = "timerfd", .age_ms = 62 },
            .{ .task_id = 3, .future_name = "steamBrioche", .depth = 1, .polls = 6, .awaited_on = "sensor", .wake_source = "uart0", .age_ms = 31 },
            .{ .task_id = 4, .future_name = "plateCourse", .depth = 2, .polls = 2, .awaited_on = "chan", .wake_source = "futex", .age_ms = 9 },
        },
    });
}
```

## Reference

From [`src/widget/async_task_tree.zig`](../../src/widget/async_task_tree.zig).

```zig
pub const AsyncTaskTree = struct {
    title: []const u8 = "Async Tasks",
    tasks: []const AsyncTaskRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_wakers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active async tasks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    await_warning_style: Style = Style.default.withFg(.yellow),
    waker_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalPolls(self: AsyncTaskTree) u64;

    pub fn takeInspect(self: *AsyncTaskTree) ?usize;

    pub fn handleKey(self: *AsyncTaskTree, key: Key) bool;

    pub fn handleMouse(self: *AsyncTaskTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AsyncTaskTree, area: Rect, buf: *Buffer) void;
};

pub const AsyncTaskRow = struct {
    task_id: u32,
    future_name: []const u8,
    depth: u8 = 0,
    polls: u32 = 0,
    awaited_on: []const u8 = "",
    wake_source: []const u8 = "",
    age_ms: u32 = 0,
};
```
