# MaintenanceCalendar

`MaintenanceCalendar`: planned change-freeze and maintenance-window schedule
flagging overlapping risky deployments.

![MaintenanceCalendar](../screenshots/maintenance_calendar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMaintenanceCalendar(s: *Stage) !void {
    try s.widget(zui.ops.MaintenanceCalendar{
        .calendar_title = "Windows: bistro-ops",
        .windows = &.{
            .{ .window_name = "Fri Dinner Freeze", .schedule_slot = "Fri 18-23", .owner_team = "sre", .kind = .change_freeze },
            .{ .window_name = "PG Minor Upgrade", .schedule_slot = "Fri 21-22", .owner_team = "dba", .kind = .risky_deploy, .overlap_conflict = true },
            .{ .window_name = "KDS Cert Rotate", .schedule_slot = "Sun 03-04", .owner_team = "sec", .kind = .maintenance },
            .{ .window_name = "Oven Firmware", .schedule_slot = "Mon 04-05", .owner_team = "iot", .kind = .maintenance },
        },
    });
}
```

## Reference

From [`src/widget/maintenance_calendar.zig`](../../src/widget/maintenance_calendar.zig).

```zig
pub const MaintenanceCalendar = struct {
    calendar_title: []const u8 = "Maintenance & Freeze Schedule",
    windows: []const MaintenanceWindowRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_owners: bool = true,
    show_conflict_flags: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No maintenance windows scheduled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clear_success_style: Style = Style.default.withFg(.green),
    freeze_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WindowKind) []const u8;

    pub fn conflictCount(self: MaintenanceCalendar) usize;

    pub fn takeInspect(self: *MaintenanceCalendar) ?usize;

    pub fn handleKey(self: *MaintenanceCalendar, key: Key) bool;

    pub fn handleMouse(self: *MaintenanceCalendar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MaintenanceCalendar, area: Rect, buf: *Buffer) void;
};

pub const WindowKind = enum {
    maintenance,
    change_freeze,
    risky_deploy,
};

pub const MaintenanceWindowRow = struct {
    window_name: []const u8,
    schedule_slot: []const u8,
    owner_team: []const u8 = "sre",
    kind: WindowKind = .maintenance,
    overlap_conflict: bool = false,
};
```
