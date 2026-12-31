# RtosTasks

`RtosTasks`: real-time OS task table (`FreeRTOS`/`Zephyr`) displaying task
priority, scheduler state, stack high-water mark gauge, and CPU load `%`.

![RtosTasks](../screenshots/rtos_tasks.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRtosTasks(s: *Stage) !void {
    try s.widget(zui.sys.RtosTasks{
        .kernel_title = "Brew Controller (Zephyr RTOS)",
        .tasks = &.{
            .{ .task_name = "boiler_pid", .priority = 2, .state = .running, .stack_used_b = 1860, .stack_total_b = 2048, .cpu_pct = 28 },
            .{ .task_name = "flow_meter", .priority = 4, .state = .ready, .stack_used_b = 720, .stack_total_b = 1536, .cpu_pct = 11 },
            .{ .task_name = "ble_telem", .priority = 9, .state = .blocked, .stack_used_b = 1120, .stack_total_b = 2048, .cpu_pct = 4 },
        },
    });
}
```

## Reference

From [`src/widget/rtos_tasks.zig`](../../src/widget/rtos_tasks.zig).

```zig
pub const RtosTasks = struct {
    kernel_title: []const u8 = "RTOS Tasks (Zephyr 3.7)",
    tasks: []const RtosTaskRow = &.{},
    selected: usize = 0,
    suspend_resume_requested: ?usize = null,
    show_stack_hwm: bool = true,
    show_cpu_pct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RTOS kernel tasks scheduled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_success_style: Style = Style.default.withFg(.green).withBold(),
    tight_stack_danger_style: Style = Style.default.withFg(.red).withBold(),
    blocked_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateTag(st: RtosTaskState) []const u8;

    pub fn tightStackCount(self: RtosTasks) usize;

    pub fn takeTaskToggle(self: *RtosTasks) ?usize;

    pub fn handleKey(self: *RtosTasks, key: Key) bool;

    pub fn handleMouse(self: *RtosTasks, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RtosTasks, area: Rect, buf: *Buffer) void;
};

pub const RtosTaskState = enum {
    running,
    ready,
    blocked,
    suspended,
};

pub const RtosTaskRow = struct {
    task_name: []const u8,
    priority: u8 = 1,
    state: RtosTaskState = .ready,
    stack_used_b: u32 = 512,
    stack_total_b: u32 = 2048,
    cpu_pct: u8 = 0,
};
```
