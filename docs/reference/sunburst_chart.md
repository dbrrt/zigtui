# SunburstChart

`SunburstChart`: concentric hierarchical rings plotted with Braille sectors,
drill-in slice selection, and a legend sidebar.

![SunburstChart](../screenshots/sunburst_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSunburstChart(s: *Stage) !void {
    try s.widget(zui.charts.SunburstChart{
        .title = "Nightly Sales",
        .selected = 2,
        .nodes = &.{
            .{ .label = "Kitchen", .value = 680, .depth = 0 },
            .{ .label = "Bar", .value = 320, .depth = 0 },
            .{ .label = "Ramen", .value = 460, .depth = 1 },
            .{ .label = "Small", .value = 220, .depth = 1 },
            .{ .label = "Sake", .value = 200, .depth = 1 },
            .{ .label = "Tea", .value = 120, .depth = 1 },
        },
    });
}
```

## Reference

From [`src/widget/sunburst_chart.zig`](../../src/widget/sunburst_chart.zig).

```zig
pub const SunburstChart = struct {
    title: []const u8 = "Sunburst",
    nodes: []const SunburstNode = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_legend: bool = true,
    empty_text: []const u8 = "No slices",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ring0_accent_style: Style = Style.default.withFg(.cyan),
    ring1_success_style: Style = Style.default.withFg(.green),
    ring2_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *SunburstChart, key: Key) bool;

    pub fn handleMouse(self: *SunburstChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SunburstChart, area: Rect, buf: *Buffer) void;
};

pub const SunburstNode = struct {
    label: []const u8,
    value: f64,
    /// Ring index (`0` is inner ring, `1` is outer child ring, etc.).
    depth: u8 = 0,
};
```
