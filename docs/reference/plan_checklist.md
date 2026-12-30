# PlanChecklist

`PlanChecklist`: an agent's step-by-step plan with completion counts,
active step spinner and status badges.

![PlanChecklist](../screenshots/plan_checklist.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPlanChecklist(s: *Stage) !void {
    const statuses = try s.once([_]zui.ai.PlanStep.Status{ .done, .done, .in_progress, .pending });
    try s.widget(zui.ai.PlanChecklist{
        .focused = true,
        .selected = 2,
        .statuses = statuses,
        .steps = &.{
            .{ .title = "Inspect dispatch queue", .note = "orders.zig" },
            .{ .title = "Reproduce unpaid hold", .note = "table 9" },
            .{ .title = "Add grace-period test", .note = "running" },
            .{ .title = "Verify full test suite" },
        },
    });
}
```

## Reference

From [`src/widget/plan_checklist.zig`](../../src/widget/plan_checklist.zig).

```zig
pub const PlanChecklist = struct {
    title: []const u8 = "Plan",
    steps: []const PlanStep = &.{},
    /// Optional mutable status overrides, one per step.
    statuses: []PlanStep.Status = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Advanced by `tick`.
    counter: usize = 0,
    show_progress: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    done_style: Style = Style.default.withFg(.green).withDim(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    failed_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tick(self: *PlanChecklist) void;

    pub fn statusAt(self: PlanChecklist, index: usize) PlanStep.Status;

    /// Number of completed or skipped steps.
    pub fn doneCount(self: PlanChecklist) usize;

    /// Arrow/page keys move; Space and Enter cycle a step's status when
    /// `statuses` is provided.
    pub fn handleKey(self: *PlanChecklist, key: Key, area: Rect) bool;

    /// Clicking a step selects it (clicking its `[ ]` checkbox cycles it when
    /// `statuses` is provided); the wheel scrolls.
    pub fn handleMouse(self: *PlanChecklist, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PlanChecklist, area: Rect, buf: *Buffer) void;
};

pub const PlanStep = struct {
    title: []const u8,
    note: []const u8 = "",
    status: Status = .pending,

    pub const Status = enum {
        pending,
        in_progress,
        done,
        skipped,
        failed,

        pub fn badge(self: Status) []const u8;

        pub fn next(self: Status) Status;
    };
};
```
