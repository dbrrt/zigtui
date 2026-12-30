# RoseChart

`RoseChart`: Nightingale coxcomb / wind-rose wedges whose radial extent
encodes directional or cyclical frequency alongside a sector legend.

![RoseChart](../screenshots/rose_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRoseChart(s: *Stage) !void {
    try s.widget(zui.charts.RoseChart{
        .title = "Covers by Daypart",
        .selected = 3,
        .sectors = &.{
            .{ .label = "Coffee", .value = 34 },
            .{ .label = "Lunch", .value = 88 },
            .{ .label = "Tea", .value = 26 },
            .{ .label = "Dinner", .value = 112 },
            .{ .label = "Supper", .value = 64 },
            .{ .label = "Late Bar", .value = 42 },
        },
    });
}
```

## Reference

From [`src/widget/rose_chart.zig`](../../src/widget/rose_chart.zig).

```zig
pub const RoseChart = struct {
    title: []const u8 = "Rose Chart",
    sectors: []const RoseSector = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_legend: bool = true,
    empty_text: []const u8 = "No sectors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    pub fn handleKey(self: *RoseChart, key: Key) bool;

    pub fn handleMouse(self: *RoseChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RoseChart, area: Rect, buf: *Buffer) void;
};

pub const RoseSector = struct {
    label: []const u8,
    value: f64,
};
```
