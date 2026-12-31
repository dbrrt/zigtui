# RaidStatusCard

`RaidStatusCard`: Linux `mdadm` / NVMe RAID array monitor (`/proc/mdstat`)
displaying RAID level, `[UU_U]` disk slot map, chunk size, and resync bar.

![RaidStatusCard](../screenshots/raid_status_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRaidStatusCard(s: *Stage) !void {
    try s.widget(zui.sys.RaidStatusCard{
        .title = "mdadm Arrays (/proc/mdstat)",
        .arrays = &.{
            .{ .array_name = "md0", .raid_level = "raid1", .slot_bitmap = "[UU]", .chunk_label = "64K", .sync_pct = 100, .state = .clean_optimal },
            .{ .array_name = "md1", .raid_level = "raid10", .slot_bitmap = "[UU_U]", .chunk_label = "512K", .sync_pct = 68, .state = .rebuilding_sync },
            .{ .array_name = "md2", .raid_level = "raid5", .slot_bitmap = "[UUU]", .chunk_label = "256K", .sync_pct = 100, .state = .clean_optimal },
        },
    });
}
```

## Reference

From [`src/widget/raid_status_card.zig`](../../src/widget/raid_status_card.zig).

```zig
pub const RaidStatusCard = struct {
    title: []const u8 = "mdadm Arrays (/proc/mdstat)",
    arrays: []const RaidArrayRow = &.{},
    selected: usize = 0,
    check_requested: ?usize = null,
    show_chunks: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No mdadm RAID arrays active",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    rebuild_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    degraded_danger_style: Style = Style.default.withFg(.red).withBold(),
    level_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn degradedArrayCount(self: RaidStatusCard) usize;

    pub fn takeCheck(self: *RaidStatusCard) ?usize;

    pub fn handleKey(self: *RaidStatusCard, key: Key) bool;

    pub fn handleMouse(self: *RaidStatusCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RaidStatusCard, area: Rect, buf: *Buffer) void;
};

pub const RaidSyncState = enum {
    clean_optimal,
    rebuilding_sync,
    degraded_failed,
};

pub const RaidArrayRow = struct {
    array_name: []const u8,
    raid_level: []const u8 = "raid10",
    slot_bitmap: []const u8 = "[UUUU]",
    chunk_label: []const u8 = "512K",
    sync_pct: u8 = 100,
    state: RaidSyncState = .clean_optimal,
};
```
