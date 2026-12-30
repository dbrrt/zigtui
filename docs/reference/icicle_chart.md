# IcicleChart

`IcicleChart`: top-down rectangular partition tree showing hierarchical
size breakdowns across depth levels.

![IcicleChart](../screenshots/icicle_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIcicleChart(s: *Stage) !void {
    try s.widget(zui.charts.IcicleChart{
        .selected = 1,
        .nodes = &.{
            .{ .label = "dinner", .value = 120, .depth = 0 },
            .{ .label = "ramen", .value = 75, .depth = 1 },
            .{ .label = "tonkotsu", .value = 45, .depth = 2 },
            .{ .label = "miso", .value = 30, .depth = 2 },
            .{ .label = "sides", .value = 45, .depth = 1 },
            .{ .label = "gyoza", .value = 27, .depth = 2 },
            .{ .label = "karaage", .value = 18, .depth = 2 },
        },
    });
}
```

## Reference

From [`src/widget/icicle_chart.zig`](../../src/widget/icicle_chart.zig).

```zig
pub const IcicleChart = struct {
    nodes: []const IcicleNode = &.{},
    show_values: bool = true,
    selected: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No hierarchy data",
    focused: bool = true,
    style: Style = .{},
    root_header_style: Style = Style.default.withBold(),
    level1_accent_style: Style = Style.default.withFg(.cyan),
    level2_success_style: Style = Style.default.withFg(.green),
    level3_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Node index chosen with Enter, once.
    pub fn takePicked(self: *IcicleChart) ?usize;

    pub fn handleKey(self: *IcicleChart, key: Key) bool;

    pub fn handleMouse(self: *IcicleChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IcicleChart, area: Rect, buf: *Buffer) void;
};

pub const IcicleNode = struct {
    label: []const u8,
    value: f64,
    depth: u8 = 0,
};
```
