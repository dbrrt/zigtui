# WatermarkTimeline

`WatermarkTimeline`: stream-processing event-time vs processing-time lag
table showing watermark skew, late-event drops/s, and window closures.

![WatermarkTimeline](../screenshots/watermark_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWatermarkTimeline(s: *Stage) !void {
    try s.widget(zui.db.WatermarkTimeline{
        .job_title = "Watermarks: flink-kds-tumbling",
        .operators = &.{
            .{ .operator_name = "src_pos_kafka", .event_time_label = "21:04:18", .watermark_lag_ms = 280, .windows_open = 2 },
            .{ .operator_name = "join_menu_cost", .event_time_label = "21:04:14", .watermark_lag_ms = 4_120, .windows_open = 4 },
            .{ .operator_name = "win_5m_revenue", .event_time_label = "21:04:01", .watermark_lag_ms = 17_200, .late_drops_per_min = 42, .windows_open = 6 },
        },
    });
}
```

## Reference

From [`src/widget/watermark_timeline.zig`](../../src/widget/watermark_timeline.zig).

```zig
pub const WatermarkTimeline = struct {
    job_title: []const u8 = "Watermarks: flink-kds-tumbling",
    warn_lag_ms: u32 = 5_000,
    operators: []const StreamOperatorWatermarkRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_late_drops: bool = true,
    show_windows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No streaming operators emitting watermarks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    aligned_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    wm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalLateDropsPerMin(self: WatermarkTimeline) u64;

    pub fn laggingCount(self: WatermarkTimeline) usize;

    pub fn takeInspect(self: *WatermarkTimeline) ?usize;

    pub fn handleKey(self: *WatermarkTimeline, key: Key) bool;

    pub fn handleMouse(self: *WatermarkTimeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WatermarkTimeline, area: Rect, buf: *Buffer) void;
};

pub const StreamOperatorWatermarkRow = struct {
    operator_name: []const u8,
    event_time_label: []const u8 = "21:04:18",
    watermark_lag_ms: u32 = 420,
    late_drops_per_min: u32 = 0,
    windows_open: u16 = 4,
};
```
