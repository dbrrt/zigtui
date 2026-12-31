# TimeSeriesChunks

`TimeSeriesChunks`: hypertable/TSDB chunk timeline showing compressed vs
uncompressed ratios, storage tiering (`NVMe`/`S3`), and retention cutoff.

![TimeSeriesChunks](../screenshots/time_series_chunks.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTimeSeriesChunks(s: *Stage) !void {
    try s.widget(zui.db.TimeSeriesChunks{
        .hypertable_title = "TSDB Chunks: oven_telemetry",
        .retention_policy = "90d",
        .chunks = &.{
            .{ .chunk_window = "2026-04-20 (today)", .tier = .hot_uncompressed, .compressed_mb = 640, .ratio_x10 = 10, .points_label = "22M" },
            .{ .chunk_window = "2026-04-19", .tier = .warm_columnar, .compressed_mb = 68, .ratio_x10 = 96, .points_label = "24M" },
            .{ .chunk_window = "2026-01-22", .tier = .cold_object_store, .compressed_mb = 62, .ratio_x10 = 102, .points_label = "23M" },
        },
    });
}
```

## Reference

From [`src/widget/time_series_chunks.zig`](../../src/widget/time_series_chunks.zig).

```zig
pub const TimeSeriesChunks = struct {
    hypertable_title: []const u8 = "TSDB Chunks: oven_telemetry",
    retention_policy: []const u8 = "90d",
    chunks: []const TsChunkRow = &.{},
    selected: usize = 0,
    compress_requested: ?usize = null,
    show_ratios: bool = true,
    show_point_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No time-series chunks materialized",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compressed_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cold_info_style: Style = Style.default.withFg(.cyan),
    expiring_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn uncompressedCount(self: TimeSeriesChunks) usize;

    pub fn totalCompressedMb(self: TimeSeriesChunks) u64;

    pub fn takeCompress(self: *TimeSeriesChunks) ?usize;

    pub fn handleKey(self: *TimeSeriesChunks, key: Key) bool;

    pub fn handleMouse(self: *TimeSeriesChunks, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TimeSeriesChunks, area: Rect, buf: *Buffer) void;
};

pub const TsChunkTier = enum {
    hot_uncompressed,
    warm_columnar,
    cold_object_store,
    expiring_retention,
};

pub const TsChunkRow = struct {
    chunk_window: []const u8,
    tier: TsChunkTier = .warm_columnar,
    compressed_mb: u32 = 120,
    ratio_x10: u16 = 94,
    points_label: []const u8 = "18M",
};
```
