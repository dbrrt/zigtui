# WalMonitor

`WalMonitor`: write-ahead log LSN rate, archived/unarchived segment count,
checkpoint distance, and pg_wal disk reserve bar.

![WalMonitor](../screenshots/wal_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWalMonitor(s: *Stage) !void {
    try s.widget(zui.db.WalMonitor{
        .cluster_name = "WAL: pg-recipes-0",
        .current_lsn = "0/9F4C18A0",
        .write_mb_per_s = 54,
        .archived_segments = 1842,
        .pending_archive = 3,
        .checkpoint_pct = 62,
        .disk_used_pct = 41,
    });
}
```

## Reference

From [`src/widget/wal_monitor.zig`](../../src/widget/wal_monitor.zig).

```zig
pub const WalMonitor = struct {
    cluster_name: []const u8 = "WAL: pg-recipes-0",
    current_lsn: []const u8 = "0/9F4C18A0",
    write_mb_per_s: u16 = 48,
    archived_segments: u32 = 1420,
    pending_archive: u16 = 4,
    checkpoint_pct: u8 = 64,
    disk_used_pct: u8 = 38,
    checkpoint_requested: bool = false,
    show_archive_stats: bool = true,
    show_checkpoint_bar: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    busy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pressure_danger_style: Style = Style.default.withFg(.red).withBold(),
    lsn_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isUnderDiskPressure(self: WalMonitor) bool;

    pub fn takeCheckpoint(self: *WalMonitor) bool;

    pub fn handleKey(self: *WalMonitor, key: Key) bool;

    pub fn handleMouse(self: *WalMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WalMonitor, area: Rect, buf: *Buffer) void;
};
```
