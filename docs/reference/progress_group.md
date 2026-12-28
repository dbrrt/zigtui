# ProgressGroup

`ProgressGroup`: several tasks with a bar each, and their total, rate and
time left.

![ProgressGroup](../screenshots/progress_group.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProgressGroup(s: *Stage) !void {
    try s.widget(zui.ProgressGroup{
        .tasks = &.{
            .{ .label = "base.tar", .done = 48 << 20, .total = 48 << 20, .state = .success },
            .{ .label = "fonts.tar", .done = 9 << 20, .total = 20 << 20 },
            .{ .label = "docs.tar", .total = 12 << 20, .state = .waiting },
        },
        .unit = .bytes,
        .elapsed_ms = 12_000,
    });
}
```

## Reference

From [`src/widget/progress_group.zig`](../../src/widget/progress_group.zig).

```zig
pub const ProgressGroup = struct {
    tasks: []const ProgressTask,
    /// First visible task.
    offset: usize = 0,
    /// How to write amounts.
    unit: enum { count, bytes } = .count,
    /// Time since the start, for the rate and the time left. Null for none.
    elapsed_ms: ?u64 = null,
    /// Show a last row with the sum of all.
    show_total: bool = true,
    style: Style = .{},
    filled_style: Style = Style.default.withFg(.blue),
    unfilled_style: Style = Style.default.withDim(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    value_style: Style = Style.default.withDim(),

    pub fn height(self: ProgressGroup) u16;

    pub const Total = struct { done: u64 = 0, total: u64 = 0, finished: usize = 0 };

    pub fn sum(self: ProgressGroup) Total;

    /// Milliseconds until everything is done at the rate so far, or null
    /// when that cannot be said.
    pub fn timeLeft(self: ProgressGroup) ?u64;

    pub fn render(self: ProgressGroup, area: Rect, buf: *Buffer) void;
};

pub const ProgressTask = struct {
    label: []const u8,
    done: u64 = 0,
    /// 0 while it is not known.
    total: u64 = 0,
    state: enum { waiting, running, success, failure } = .running,
};
```
