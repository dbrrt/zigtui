# BackupStatus

`BackupStatus`: backup targets with schedule, recovery-point age, snapshot
count, size, verification badge, and verify/restore requests.

![BackupStatus](../screenshots/backup_status.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBackupStatus(s: *Stage) !void {
    try s.widget(zui.ops.BackupStatus{
        .rpo_warn_ms = 14_400_000,
        .selected = 0,
        .targets = &.{
            .{ .name = "orders-pg", .schedule = "15m", .rpo_age_ms = 720_000, .snapshots = 96, .size_bytes = 6 * 1024 * 1024 * 1024, .status = .verified },
            .{ .name = "menu-blobs", .schedule = "hourly", .rpo_age_ms = 2_400_000, .snapshots = 48, .size_bytes = 840 * 1024 * 1024, .status = .pending },
            .{ .name = "receipts-s3", .schedule = "daily", .rpo_age_ms = 93_600_000, .snapshots = 14, .size_bytes = 18 * 1024 * 1024 * 1024, .status = .failed },
        },
    });
}
```

## Reference

From [`src/widget/backup_status.zig`](../../src/widget/backup_status.zig).

```zig
pub const BackupStatus = struct {
    targets: []const BackupTarget = &.{},
    rpo_warn_ms: u64 = 86_400_000,
    show_schedule: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No backup targets",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BackupAction, index: usize };

    /// Pending `.inspect`, `.verify`, or `.restore` request, once.
    pub fn takeRequest(self: *BackupStatus) ?Request;

    /// `v` verifies, `r` restores, and Enter inspects the selected target.
    pub fn handleKey(self: *BackupStatus, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *BackupStatus, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BackupStatus, area: Rect, buf: *Buffer) void;
};

pub const BackupVerify = enum { verified, pending, failed };

pub const BackupAction = enum { inspect, verify, restore };

pub const BackupTarget = struct {
    name: []const u8,
    schedule: []const u8 = "",
    rpo_age_ms: u64 = 0,
    snapshots: u32 = 0,
    size_bytes: u64 = 0,
    status: BackupVerify = .verified,
};
```
