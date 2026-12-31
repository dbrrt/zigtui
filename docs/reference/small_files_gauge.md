# SmallFilesGauge

`SmallFilesGauge`: partition Parquet/ORC file-size distribution flagging
small-file fragmentation (`< 16MB`) and estimated bin-pack compaction gain.

![SmallFilesGauge](../screenshots/small_files_gauge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSmallFilesGauge(s: *Stage) !void {
    try s.widget(zui.db.SmallFilesGauge{
        .table_title = "Small Files: lake.kds_events",
        .target_file_mb = 128,
        .partitions = &.{
            .{ .partition_key = "dt=2026-04-20", .file_count = 1480, .avg_file_mb = 3, .small_pct = 94, .est_target_files = 35 },
            .{ .partition_key = "dt=2026-04-19", .file_count = 32, .avg_file_mb = 124, .small_pct = 6, .est_target_files = 31 },
            .{ .partition_key = "dt=2026-04-18", .file_count = 29, .avg_file_mb = 128, .small_pct = 4, .est_target_files = 29 },
        },
    });
}
```

## Reference

From [`src/widget/small_files_gauge.zig`](../../src/widget/small_files_gauge.zig).

```zig
pub const SmallFilesGauge = struct {
    table_title: []const u8 = "Small-Files Audit: lake.kds_events",
    target_file_mb: u16 = 128,
    warn_small_pct: u8 = 50,
    partitions: []const PartitionFilesRow = &.{},
    selected: usize = 0,
    optimize_requested: ?usize = null,
    show_binpack_est: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lakehouse partitions scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    fragmented_danger_style: Style = Style.default.withFg(.red).withBold(),
    pack_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn fragmentedCount(self: SmallFilesGauge) usize;

    pub fn takeOptimize(self: *SmallFilesGauge) ?usize;

    pub fn handleKey(self: *SmallFilesGauge, key: Key) bool;

    pub fn handleMouse(self: *SmallFilesGauge, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SmallFilesGauge, area: Rect, buf: *Buffer) void;
};

pub const PartitionFilesRow = struct {
    partition_key: []const u8,
    file_count: u32 = 420,
    avg_file_mb: u16 = 8,
    small_pct: u8 = 72,
    est_target_files: u16 = 16,
};
```
