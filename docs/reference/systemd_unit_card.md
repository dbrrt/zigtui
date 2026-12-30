# SystemdUnitCard

`SystemdUnitCard`: service unit detail card displaying active state, PID,
memory, restart count, drop-in paths, dependencies, and journal tail lines.

![SystemdUnitCard](../screenshots/systemd_unit_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSystemdUnitCard(s: *Stage) !void {
    try s.widget(zui.sys.SystemdUnitCard{
        .unit = "kds-broker.service",
        .state = .active,
        .sub_state = "running",
        .pid = 4120,
        .memory_bytes = 68 * 1024 * 1024,
        .restarts = 1,
        .unit_path = "/etc/systemd/system/kds-broker.service",
        .drop_in = "10-lan.conf",
        .dependencies = "After=network-online.target postgres.service",
        .journal = &.{
            "19:38:04 connected 6 kitchen display tablets",
            "19:41:12 WARN ticket #1084 printer paper low",
            "19:42:01 flushed 42 events to audit sink",
        },
    });
}
```

## Reference

From [`src/widget/systemd_unit_card.zig`](../../src/widget/systemd_unit_card.zig).

```zig
pub const SystemdUnitCard = struct {
    unit: []const u8 = "service",
    state: UnitActiveState = .active,
    sub_state: []const u8 = "running",
    pid: u32 = 0,
    memory_bytes: u64 = 0,
    restarts: u32 = 0,
    unit_path: []const u8 = "",
    drop_in: []const u8 = "",
    dependencies: []const u8 = "",
    journal: []const []const u8 = &.{},
    action: ?UnitAction = null,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    path_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Unit control action triggered by `r` (restart), `s` (stop), or `l` (reload), once.
    pub fn takeAction(self: *SystemdUnitCard) ?UnitAction;

    pub fn handleKey(self: *SystemdUnitCard, key: Key) bool;

    pub fn handleMouse(self: *SystemdUnitCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SystemdUnitCard, area: Rect, buf: *Buffer) void;
};

pub const UnitActiveState = enum { active, reloading, activating, inactive, failed };

pub const UnitAction = enum { restart, stop, reload };
```
