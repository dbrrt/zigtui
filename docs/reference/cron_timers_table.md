# CronTimersTable

`CronTimersTable`: unified `systemd.timer`, `cron`, and `launchd` schedule
table displaying next trigger countdown, missed runs, and last exit status.

![CronTimersTable](../screenshots/cron_timers_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCronTimersTable(s: *Stage) !void {
    try s.widget(zui.sys.CronTimersTable{
        .title = "Bistro Timers & Cron Jobs",
        .timers = &.{
            .{ .backend = .systemd_timer, .unit_or_spec = "pg-wal-sync.timer", .next_due = "4m12s", .last_exit = 0 },
            .{ .backend = .cron_job, .unit_or_spec = "pos-settlement.sh", .next_due = "28m", .last_exit = 2, .missed_runs = 1 },
            .{ .backend = .systemd_timer, .unit_or_spec = "haccp-temp-log.timer", .next_due = "45s", .last_exit = 0 },
        },
    });
}
```

## Reference

From [`src/widget/cron_timers_table.zig`](../../src/widget/cron_timers_table.zig).

```zig
pub const CronTimersTable = struct {
    title: []const u8 = "Scheduled Timers & Cron",
    timers: []const CronTimerRow = &.{},
    selected: usize = 0,
    trigger_now_requested: ?usize = null,
    show_backend: bool = true,
    show_exit_code: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No scheduled timers registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    missed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    backend_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn backendTag(b: TimerBackendKind) []const u8;

    pub fn failingCount(self: CronTimersTable) usize;

    pub fn takeTriggerNow(self: *CronTimersTable) ?usize;

    pub fn handleKey(self: *CronTimersTable, key: Key) bool;

    pub fn handleMouse(self: *CronTimersTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CronTimersTable, area: Rect, buf: *Buffer) void;
};

pub const TimerBackendKind = enum {
    systemd_timer,
    cron_job,
    launchd_agent,
};

pub const CronTimerRow = struct {
    backend: TimerBackendKind = .systemd_timer,
    unit_or_spec: []const u8,
    next_due: []const u8,
    last_exit: i16 = 0,
    missed_runs: u16 = 0,
    enabled: bool = true,
};
```
