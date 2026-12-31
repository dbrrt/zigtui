# SequenceMonitor

`SequenceMonitor`: auto-increment and sequence exhaustion table ranking `%`
of `i32`/`i64` maximum consumed, daily burn rate, and days-to-wrap warning.

![SequenceMonitor](../screenshots/sequence_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSequenceMonitor(s: *Stage) !void {
    try s.widget(zui.db.SequenceMonitor{
        .title = "Sequences: pg-bistro",
        .sequences = &.{
            .{ .sequence_name = "order_lines_id_seq", .width = .int32, .used_pct = 92, .burn_per_day_label = "4.2M/d", .days_left = 41 },
            .{ .sequence_name = "receipts_no_seq", .width = .int32, .used_pct = 78, .burn_per_day_label = "1.8M/d", .days_left = 260 },
            .{ .sequence_name = "kds_events_id_seq", .width = .int64, .used_pct = 14, .burn_per_day_label = "9.5M/d", .days_left = 9999 },
        },
    });
}
```

## Reference

From [`src/widget/sequence_monitor.zig`](../../src/widget/sequence_monitor.zig).

```zig
pub const SequenceMonitor = struct {
    title: []const u8 = "Sequence Exhaustion Watch",
    warn_used_pct: u8 = 75,
    crit_used_pct: u8 = 90,
    sequences: []const SequenceUsageRow = &.{},
    selected: usize = 0,
    upgrade_requested: ?usize = null,
    show_burn_rate: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No database sequences tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    width_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn criticalCount(self: SequenceMonitor) usize;

    pub fn takeUpgrade(self: *SequenceMonitor) ?usize;

    pub fn handleKey(self: *SequenceMonitor, key: Key) bool;

    pub fn handleMouse(self: *SequenceMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SequenceMonitor, area: Rect, buf: *Buffer) void;
};

pub const DbSequenceWidth = enum {
    int32,
    int64,
};

pub const SequenceUsageRow = struct {
    sequence_name: []const u8,
    width: DbSequenceWidth = .int32,
    used_pct: u8 = 12,
    burn_per_day_label: []const u8 = "1.4M/d",
    days_left: u16 = 420,
};
```
