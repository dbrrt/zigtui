# GoalFunnel

`GoalFunnel`: stepwise conversion funnel bars showing top-of-funnel share,
stage-to-stage drop-off rates, and comparison segment conversion deltas.

![GoalFunnel](../screenshots/goal_funnel.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGoalFunnel(s: *Stage) !void {
    try s.widget(zui.charts.GoalFunnel{
        .title = "Dinner Booking Funnel",
        .selected = 2,
        .steps = &.{
            .{ .name = "View Menu", .primary_count = 3200, .compare_count = 3000 },
            .{ .name = "Pick Seat", .primary_count = 1984, .compare_count = 1710 },
            .{ .name = "Add Notes", .primary_count = 1280, .compare_count = 1050 },
            .{ .name = "Confirmed", .primary_count = 928, .compare_count = 720 },
        },
    });
}
```

## Reference

From [`src/widget/goal_funnel.zig`](../../src/widget/goal_funnel.zig).

```zig
pub const GoalFunnel = struct {
    title: []const u8 = "Goal Funnel",
    primary_label: []const u8 = "Curr",
    compare_label: []const u8 = "Prev",
    steps: []const GoalFunnelStep = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No funnel steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    compare_info_style: Style = Style.default.withFg(.magenta),
    gain_success_style: Style = Style.default.withFg(.green),
    drop_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn primarySharePct(self: GoalFunnel, idx: usize) f64;

    pub fn compareSharePct(self: GoalFunnel, idx: usize) f64;

    pub fn stepDropPct(self: GoalFunnel, idx: usize) f64;

    pub fn handleKey(self: *GoalFunnel, key: Key) bool;

    pub fn handleMouse(self: *GoalFunnel, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GoalFunnel, area: Rect, buf: *Buffer) void;
};

pub const GoalFunnelStep = struct {
    name: []const u8,
    primary_count: f64,
    compare_count: f64 = 0,
};
```
