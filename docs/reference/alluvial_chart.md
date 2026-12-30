# AlluvialChart

`AlluvialChart`: multi-stage categorical flow ribbons tracking cohort
transitions across three or more ordered stages.

![AlluvialChart](../screenshots/alluvial_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAlluvialChart(s: *Stage) !void {
    try s.widget(zui.charts.AlluvialChart{
        .title = "Diner Cohort Flow",
        .selected = 0,
        .stages = &.{
            .{ .name = "Channel", .categories = &.{ "Walk-in", "Booking", "Delivery" } },
            .{ .name = "Order", .categories = &.{ "Ramen", "Tasting" } },
            .{ .name = "Loyalty", .categories = &.{ "Member", "Casual" } },
        },
        .flows = &.{
            .{ .nodes = &.{ 1, 1, 0 }, .weight = 38 },
            .{ .nodes = &.{ 0, 0, 0 }, .weight = 26 },
            .{ .nodes = &.{ 0, 0, 1 }, .weight = 18 },
            .{ .nodes = &.{ 2, 0, 1 }, .weight = 22 },
            .{ .nodes = &.{ 1, 0, 0 }, .weight = 14 },
        },
    });
}
```

## Reference

From [`src/widget/alluvial_chart.zig`](../../src/widget/alluvial_chart.zig).

```zig
pub const AlluvialChart = struct {
    title: []const u8 = "Alluvial",
    stages: []const AlluvialStage = &.{},
    flows: []const AlluvialFlow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No flows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    pillar_border_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    pub fn handleKey(self: *AlluvialChart, key: Key) bool;

    pub fn handleMouse(self: *AlluvialChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AlluvialChart, area: Rect, buf: *Buffer) void;
};

pub const AlluvialStage = struct {
    name: []const u8,
    categories: []const []const u8,
};

pub const AlluvialFlow = struct {
    /// Category index at each stage (`nodes.len >= stages.len`).
    nodes: []const usize,
    weight: f64,
};
```
