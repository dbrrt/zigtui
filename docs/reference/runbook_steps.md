# RunbookSteps

`RunbookSteps`: operational runbook checklist mixing automated commands and
manual verification steps with execution state and duration.

![RunbookSteps](../screenshots/runbook_steps.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRunbookSteps(s: *Stage) !void {
    try s.widget(zui.ops.RunbookSteps{
        .selected = 1,
        .steps = &.{
            .{ .title = "Drain counter traffic", .command = "lb drain", .state = .done, .duration_ms = 4_000 },
            .{ .title = "Confirm ticket queue empty", .manual = true, .state = .running },
            .{ .title = "Apply schema migration", .command = "db migrate", .state = .pending },
            .{ .title = "Reopen dining room pool", .command = "lb undrain", .state = .pending },
        },
    });
}
```

## Reference

From [`src/widget/runbook_steps.zig`](../../src/widget/runbook_steps.zig).

```zig
pub const RunbookSteps = struct {
    steps: []const RunbookStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No runbook steps",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    running_style: Style = Style.default.withFg(.cyan),
    danger_style: Style = Style.default.withFg(.red),
    command_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { run: usize, toggle_done: usize, skip: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *RunbookSteps) ?Request;

    /// Number of steps marked done.
    pub fn doneCount(self: RunbookSteps) usize;

    /// Enter or `r` runs an automated step (or toggles a manual one), Space
    /// toggles completion, and `s` skips a step.
    pub fn handleKey(self: *RunbookSteps, key: Key, area: Rect) bool;

    /// A click selects, a double click runs or toggles, and the wheel scrolls.
    pub fn handleMouse(self: *RunbookSteps, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RunbookSteps, area: Rect, buf: *Buffer) void;
};

pub const RunbookStep = struct {
    title: []const u8,
    command: []const u8 = "",
    state: enum { pending, running, done, failed, skipped } = .pending,
    manual: bool = false,
    duration_ms: u64 = 0,
};
```
