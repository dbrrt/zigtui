# GanttChart

`GanttChart`: tasks on a time axis, with what they wait for.

![GanttChart](../screenshots/gantt_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGanttChart(s: *Stage) !void {
    try s.widget(zui.GanttChart{
        .tasks = &.{
            .{ .name = "Menu", .start = 0, .end = 5, .progress = 1 },
            .{ .name = "Kitchen", .start = 2, .end = 12, .progress = 0.7 },
            .{ .name = "Staff", .start = 7, .end = 14, .progress = 0.3, .after = &.{0} },
            .{ .name = "Tasting", .start = 15, .end = 18, .after = &.{1} },
            .{ .name = "Opening", .start = 20, .end = 21, .after = &.{ 2, 3 } },
        },
        .label_width = 8,
        .axis = .{ .title = "days" },
        .now = 9,
        .selected = 1,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/gantt_chart.zig`](../../src/widget/gantt_chart.zig).

```zig
pub const GanttChart = struct {
    tasks: []const GanttTask,
    /// Defaults to the range of the tasks.
    bounds: ?[2]f64 = null,
    axis: Axis = .{},
    /// Draws a line at this time.
    now: ?f64 = null,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    label_width: u16 = 16,
    label_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    border_style: Style = Style.default.withDim(),
    now_style: Style = Style.default.withFg(.red),

    /// Up, Down, paging, Home and End move. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *GanttChart, key: Key, area: Rect) bool;

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GanttChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GanttChart, area: Rect, buf: *Buffer) void;
};

pub const GanttTask = struct {
    name: []const u8,
    /// In any unit, such as days since the start of the project.
    start: f64,
    end: f64,
    /// Part that is done, from 0 to 1.
    progress: f64 = 0,
    /// Indexes of the tasks that must end first.
    after: []const usize = &.{},
    style: Style = .{},
};
```
