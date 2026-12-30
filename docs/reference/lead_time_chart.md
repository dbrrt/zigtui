# LeadTimeChart

`LeadTimeChart`: cycle-time scatter across delivered items overlaid with
`p50`, `p85`, and `p95` horizontal percentile SLA bands.

![LeadTimeChart](../screenshots/lead_time_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLeadTimeChart(s: *Stage) !void {
    try s.widget(zui.charts.LeadTimeChart{
        .title = "Order-to-Pass Time",
        .unit = "m",
        .selected = 7,
        .items = &.{
            .{ .label = "#201", .day = 1, .lead_time = 7.5 },
            .{ .label = "#202", .day = 2, .lead_time = 9.0 },
            .{ .label = "#203", .day = 3, .lead_time = 11.2 },
            .{ .label = "#204", .day = 4, .lead_time = 8.4 },
            .{ .label = "#205", .day = 5, .lead_time = 18.6 },
            .{ .label = "#206", .day = 6, .lead_time = 10.1 },
            .{ .label = "#207", .day = 7, .lead_time = 9.4 },
            .{ .label = "#208", .day = 8, .lead_time = 22.8 },
            .{ .label = "#209", .day = 9, .lead_time = 11.0 },
            .{ .label = "#210", .day = 10, .lead_time = 8.8 },
            .{ .label = "#211", .day = 11, .lead_time = 12.4 },
            .{ .label = "#212", .day = 12, .lead_time = 9.6 },
        },
    });
}
```

## Reference

From [`src/widget/lead_time_chart.zig`](../../src/widget/lead_time_chart.zig).

```zig
pub const LeadTimeChart = struct {
    title: []const u8 = "Lead Time",
    items: []const LeadTimeItem = &.{},
    unit: []const u8 = "d",
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No items",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    outlier_danger_style: Style = Style.default.withFg(.red).withBold(),
    p50_success_style: Style = Style.default.withFg(.green),
    p85_warning_style: Style = Style.default.withFg(.yellow),
    p95_muted_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn percentile(self: LeadTimeChart, q: f64) f64;

    pub fn handleKey(self: *LeadTimeChart, key: Key) bool;

    pub fn handleMouse(self: *LeadTimeChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LeadTimeChart, area: Rect, buf: *Buffer) void;
};

pub const LeadTimeItem = struct {
    label: []const u8 = "",
    day: f64,
    lead_time: f64,
};
```
