# BurnupChart

`BurnupChart`: completed work and total scope lines converging toward a
projected milestone completion step.

![BurnupChart](../screenshots/burnup_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBurnupChart(s: *Stage) !void {
    try s.widget(zui.charts.BurnupChart{
        .title = "Winter Menu Launch",
        .selected = 4,
        .steps = &.{
            .{ .label = "W1", .completed = 6, .scope = 44 },
            .{ .label = "W2", .completed = 13, .scope = 44 },
            .{ .label = "W3", .completed = 21, .scope = 48 },
            .{ .label = "W4", .completed = 29, .scope = 48 },
            .{ .label = "W5", .completed = 37, .scope = 50 },
        },
    });
}
```

## Reference

From [`src/widget/burnup_chart.zig`](../../src/widget/burnup_chart.zig).

```zig
pub const BurnupChart = struct {
    title: []const u8 = "Burnup",
    steps: []const BurnupStep = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No sprints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    scope_warning_style: Style = Style.default.withFg(.yellow),
    forecast_info_style: Style = Style.default.withFg(.cyan),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Projected zero-indexed period where linear velocity crosses latest scope.
    pub fn forecastStep(self: BurnupChart) ?f64;

    pub fn handleKey(self: *BurnupChart, key: Key) bool;

    pub fn handleMouse(self: *BurnupChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BurnupChart, area: Rect, buf: *Buffer) void;
};

pub const BurnupStep = struct {
    label: []const u8 = "",
    completed: f64,
    scope: f64,
};
```
