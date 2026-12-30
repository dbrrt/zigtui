# TaskRunner

`TaskRunner`: tasks that run side by side, each with the end of what it
wrote.

![TaskRunner](../screenshots/task_runner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTaskRunner(s: *Stage) !void {
    try s.widget(zui.dev.TaskRunner{
        .selected = 1,
        .tasks = &.{
            .{ .name = "build", .state = .done, .elapsed_ms = 12_400 },
            .{ .name = "serve --watch", .state = .running, .elapsed_ms = 754_000, .output = "listening on :8080\nGET /menu 200 4ms\nPOST /orders 201 18ms\n" },
            .{ .name = "test --watch", .state = .failed, .elapsed_ms = 3_100, .output = "running 41 tests\na table is served once: expected 1, found 2\n1 failed, 40 passed" },
            .{ .name = "docs", .state = .stopped, .elapsed_ms = 60_000 },
            .{ .name = "deploy" },
        },
    });
}
```

## Reference

From [`src/widget/task_runner.zig`](../../src/widget/task_runner.zig).

```zig
pub const TaskRunner = struct {
    tasks: []const RunnerTask = &.{},
    selected: usize = 0,
    request: ?Request = null,
    /// Lines of output of a task that runs or failed.
    tail: u16 = 2,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    done_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { restart: usize, stop: usize, open: usize };

    /// What was asked for, once.
    pub fn takeRequest(self: *TaskRunner) ?Request;

    /// Up and Down go from task to task. `r` starts one again, `s` stops it
    /// and Enter opens all it wrote.
    pub fn handleKey(self: *TaskRunner, key: Key) bool;

    /// A click selects a task, and a double click opens it.
    pub fn handleMouse(self: *TaskRunner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TaskRunner, area: Rect, buf: *Buffer) void;
};

pub const RunnerTask = struct {
    name: []const u8,
    state: State = .waiting,
    elapsed_ms: u64 = 0,
    /// All it wrote. The last lines are shown.
    output: []const u8 = "",

    pub const State = enum { waiting, running, done, failed, stopped };
};
```
