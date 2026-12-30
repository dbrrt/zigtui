# KpiScorecard

`KpiScorecard`: multi-metric executive scorecard table pairing actual vs
target values, bullet progress bar with target tick, and trailing sparkline.

![KpiScorecard](../screenshots/kpi_scorecard.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKpiScorecard(s: *Stage) !void {
    try s.widget(zui.charts.KpiScorecard{
        .title = "Bistro Weekly KPIs",
        .selected = 0,
        .metrics = &.{
            .{ .name = "Covers", .actual = 842, .target = 800, .history = &.{ 710, 745, 768, 790, 815, 842 } },
            .{ .name = "Avg Check", .actual = 68, .target = 65, .unit = "$", .history = &.{ 61, 63, 62, 65, 66, 68 } },
            .{ .name = "Food Cost", .actual = 27.2, .target = 28.0, .unit = "%", .higher_is_better = false, .history = &.{ 30.1, 29.4, 28.8, 28.1, 27.6, 27.2 } },
            .{ .name = "Turn Time", .actual = 54, .target = 48, .unit = "m", .higher_is_better = false, .history = &.{ 58, 57, 55, 56, 55, 54 } },
        },
    });
}
```

## Reference

From [`src/widget/kpi_scorecard.zig`](../../src/widget/kpi_scorecard.zig).

```zig
pub const KpiScorecard = struct {
    title: []const u8 = "KPI Scorecard",
    metrics: []const KpiRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No KPIs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_track_success_style: Style = Style.default.withFg(.green).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow),
    off_track_danger_style: Style = Style.default.withFg(.red).withBold(),
    spark_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn attainmentRatio(row: KpiRow) f64;

    pub fn handleKey(self: *KpiScorecard, key: Key) bool;

    pub fn handleMouse(self: *KpiScorecard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KpiScorecard, area: Rect, buf: *Buffer) void;
};

pub const KpiRow = struct {
    name: []const u8,
    actual: f64,
    target: f64,
    unit: []const u8 = "",
    higher_is_better: bool = true,
    history: []const f64 = &.{},
};
```
