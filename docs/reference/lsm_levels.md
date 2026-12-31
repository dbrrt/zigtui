# LsmLevels

`LsmLevels`: LSM-tree level ladder (`L0`..`L6`) showing SSTable counts,
size vs target budget bars, space amplification, and active compactions.

![LsmLevels](../screenshots/lsm_levels.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLsmLevels(s: *Stage) !void {
    try s.widget(zui.db.LsmLevels{
        .engine_title = "LSM Ladder: rocksdb-menu",
        .space_amp_x10 = 13,
        .levels = &.{
            .{ .level_label = "L0 memtable", .sstable_count = 12, .size_mb = 192, .budget_mb = 256, .compacting = true },
            .{ .level_label = "L1 sorted", .sstable_count = 28, .size_mb = 620, .budget_mb = 512 },
            .{ .level_label = "L2 warm", .sstable_count = 94, .size_mb = 2840, .budget_mb = 4096 },
            .{ .level_label = "L3 archive", .sstable_count = 310, .size_mb = 18400, .budget_mb = 32768 },
        },
    });
}
```

## Reference

From [`src/widget/lsm_levels.zig`](../../src/widget/lsm_levels.zig).

```zig
pub const LsmLevels = struct {
    engine_title: []const u8 = "LSM Ladder: rocksdb-menu",
    space_amp_x10: u16 = 13,
    l0_stall_files: u16 = 20,
    levels: []const LsmLevelRow = &.{},
    selected: usize = 0,
    compact_requested: ?usize = null,
    show_sstable_counts: bool = true,
    show_budget_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LSM levels initialized",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    within_success_style: Style = Style.default.withFg(.green),
    compact_info_style: Style = Style.default.withFg(.cyan).withBold(),
    over_budget_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stall_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn overBudgetCount(self: LsmLevels) usize;

    pub fn totalSstables(self: LsmLevels) u32;

    pub fn takeCompact(self: *LsmLevels) ?usize;

    pub fn handleKey(self: *LsmLevels, key: Key) bool;

    pub fn handleMouse(self: *LsmLevels, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LsmLevels, area: Rect, buf: *Buffer) void;
};

pub const LsmLevelRow = struct {
    level_label: []const u8,
    sstable_count: u16 = 4,
    size_mb: u32 = 256,
    budget_mb: u32 = 512,
    compacting: bool = false,
};
```
