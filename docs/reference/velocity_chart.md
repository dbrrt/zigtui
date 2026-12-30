# VelocityChart

`VelocityChart`: iteration planned vs completed vertical bars overlaid with
a rolling 3-sprint average velocity line.

![VelocityChart](../screenshots/velocity_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVelocityChart(s: *Stage) !void {
    try s.widget(zui.charts.VelocityChart{
        .title = "R&D Test Kitchen Velocity",
        .selected = 4,
        .sprints = &.{
            .{ .label = "S1", .planned = 26, .completed = 22 },
            .{ .label = "S2", .planned = 28, .completed = 27 },
            .{ .label = "S3", .planned = 30, .completed = 32 },
            .{ .label = "S4", .planned = 34, .completed = 31 },
            .{ .label = "S5", .planned = 34, .completed = 36 },
            .{ .label = "S6", .planned = 38, .completed = 37 },
        },
    });
}
```

## Reference

From [`src/widget/velocity_chart.zig`](../../src/widget/velocity_chart.zig).

```zig
pub const VelocityChart = struct {
    title: []const u8 = "Velocity",
    sprints: []const VelocitySprint = &.{},
    rolling_window: usize = 3,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No sprints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    planned_muted_style: Style = Style.default.withFg(.blue),
    completed_success_style: Style = Style.default.withFg(.green).withBold(),
    average_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rollingAverage(self: VelocityChart, idx: usize) f64;

    pub fn handleKey(self: *VelocityChart, key: Key) bool;

    pub fn handleMouse(self: *VelocityChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VelocityChart, area: Rect, buf: *Buffer) void;
};

pub const VelocitySprint = struct {
    label: []const u8 = "",
    planned: f64,
    completed: f64,
};
```
