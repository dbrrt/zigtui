# ReplicationSlots

`ReplicationSlots`: logical and physical replication slots table tracking
active flag, retained WAL megabytes, confirmed flush LSN, and drop guard.

![ReplicationSlots](../screenshots/replication_slots.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReplicationSlots(s: *Stage) !void {
    try s.widget(zui.db.ReplicationSlots{
        .title = "Replication Slots: pg-bistro",
        .slots = &.{
            .{ .slot_name = "eu_dining_standby", .kind = .physical, .active = true, .retained_wal_mb = 48, .flush_lsn = "0/9F4B00" },
            .{ .slot_name = "cdc_menu_debezium", .kind = .logical, .active = false, .retained_wal_mb = 2840, .flush_lsn = "0/9A1200" },
            .{ .slot_name = "bi_warehouse_pub", .kind = .logical, .active = true, .retained_wal_mb = 128, .flush_lsn = "0/9F4100" },
        },
    });
}
```

## Reference

From [`src/widget/replication_slots.zig`](../../src/widget/replication_slots.zig).

```zig
pub const ReplicationSlots = struct {
    title: []const u8 = "Replication Slots",
    warn_retained_mb: u32 = 1024,
    slots: []const ReplicationSlotRow = &.{},
    selected: usize = 0,
    drop_requested: ?usize = null,
    show_lsn: bool = true,
    show_kinds: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No replication slots configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    bloat_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    inactive_danger_style: Style = Style.default.withFg(.red).withBold(),
    lsn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn inactiveCount(self: ReplicationSlots) usize;

    pub fn totalRetainedWalMb(self: ReplicationSlots) u64;

    pub fn takeDrop(self: *ReplicationSlots) ?usize;

    pub fn handleKey(self: *ReplicationSlots, key: Key) bool;

    pub fn handleMouse(self: *ReplicationSlots, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReplicationSlots, area: Rect, buf: *Buffer) void;
};

pub const ReplicationSlotKind = enum {
    physical,
    logical,
};

pub const ReplicationSlotRow = struct {
    slot_name: []const u8,
    kind: ReplicationSlotKind = .logical,
    active: bool = true,
    retained_wal_mb: u32 = 64,
    flush_lsn: []const u8 = "0/9F4B00",
};
```
