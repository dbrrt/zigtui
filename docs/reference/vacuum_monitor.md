# VacuumMonitor

`VacuumMonitor`: database table dead-tuple ratio, bloat size, vacuum state,
and last analyze age with manual vacuum trigger.

![VacuumMonitor](../screenshots/vacuum_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVacuumMonitor(s: *Stage) !void {
    try s.widget(zui.db.VacuumMonitor{
        .selected = 0,
        .tables = &.{
            .{ .name = "orders", .dead_ratio = 0.28, .bloat_bytes = 420 * 1024 * 1024, .analyze_age_ms = 5_400_000, .vacuuming = true },
            .{ .name = "line_items", .dead_ratio = 0.17, .bloat_bytes = 190 * 1024 * 1024, .analyze_age_ms = 1_800_000 },
            .{ .name = "reservations", .dead_ratio = 0.04, .bloat_bytes = 24 * 1024 * 1024, .analyze_age_ms = 600_000 },
            .{ .name = "stock_moves", .dead_ratio = 0.34, .bloat_bytes = 610 * 1024 * 1024, .analyze_age_ms = 14_400_000 },
        },
    });
}
```

## Reference

From [`src/widget/vacuum_monitor.zig`](../../src/widget/vacuum_monitor.zig).

```zig
pub const VacuumMonitor = struct {
    tables: []const VacuumTable = &.{},
    warn_ratio: f64 = 0.15,
    show_header: bool = true,
    show_analyze_age: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    vacuum_requested: ?usize = null,
    empty_text: []const u8 = "No tables tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    bloat_warning_style: Style = Style.default.withFg(.yellow),
    critical_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Table index requested for manual `VACUUM ANALYZE`, once.
    pub fn takeVacuumRequest(self: *VacuumMonitor) ?usize;

    /// `v`/Enter triggers a vacuum request on the selected table.
    pub fn handleKey(self: *VacuumMonitor, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *VacuumMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VacuumMonitor, area: Rect, buf: *Buffer) void;
};

pub const VacuumTable = struct {
    name: []const u8,
    dead_ratio: f64 = 0,
    bloat_bytes: u64 = 0,
    analyze_age_ms: u64 = 0,
    vacuuming: bool = false,
};
```
