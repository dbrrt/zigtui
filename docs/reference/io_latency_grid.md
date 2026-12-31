# IoLatencyGrid

`IoLatencyGrid`: block and syscall I/O latency heat histogram over rolling
time slices (`1us` to `1s`) with p99 tail flags and per-bucket totals.

![IoLatencyGrid](../screenshots/io_latency_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIoLatencyGrid(s: *Stage) !void {
    try s.widget(zui.dev.IoLatencyGrid{
        .device_name = "nvme0n1 (order_wal)",
        .time_window = "t-8s..now",
        .buckets = &.{
            .{ .bucket_label = "4-16us", .counts = .{ 44, 58, 62, 51, 49, 60, 55, 53 } },
            .{ .bucket_label = "16-64us", .counts = .{ 80, 74, 88, 92, 79, 85, 90, 84 } },
            .{ .bucket_label = "256us-1ms", .counts = .{ 18, 22, 31, 40, 26, 19, 24, 21 } },
            .{ .bucket_label = "4-16ms", .counts = .{ 0, 4, 12, 28, 9, 2, 1, 5 }, .p99_flag = true },
            .{ .bucket_label = ">64ms", .counts = .{ 0, 0, 1, 3, 0, 0, 0, 0 } },
        },
    });
}
```

## Reference

From [`src/widget/io_latency_grid.zig`](../../src/widget/io_latency_grid.zig).

```zig
pub const IoLatencyGrid = struct {
    device_name: []const u8 = "nvme0n1 (pwrite64)",
    time_window: []const u8 = "t-8s..now",
    buckets: []const IoBucketRow = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_totals: bool = true,
    show_p99_markers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No I/O latency buckets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cool_info_style: Style = Style.default.withFg(.cyan),
    idle_muted_style: Style = Style.default.withDim(),
    p99_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bucketSum(b: IoBucketRow) u32;

    pub fn totalOps(self: IoLatencyGrid) u64;

    pub fn takeDrill(self: *IoLatencyGrid) ?usize;

    pub fn handleKey(self: *IoLatencyGrid, key: Key) bool;

    pub fn handleMouse(self: *IoLatencyGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IoLatencyGrid, area: Rect, buf: *Buffer) void;
};

pub const IoBucketRow = struct {
    bucket_label: []const u8,
    counts: [8]u16 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    p99_flag: bool = false,
};
```
