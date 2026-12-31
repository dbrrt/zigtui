# CompactionQueue

`CompactionQueue`: background LSM compaction/merge jobs table with input and
output megabytes, throughput MB/s, progress `%`, and write-stall alerts.

![CompactionQueue](../screenshots/compaction_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCompactionQueue(s: *Stage) !void {
    try s.widget(zui.db.CompactionQueue{
        .title = "Compactions: rocksdb-menu",
        .jobs = &.{
            .{ .job_label = "cf_orders#84", .span_spec = "L0▸L1", .input_mb = 384, .output_mb = 290, .rate_mb_s = 160, .progress_pct = 74, .state = .write_stalled },
            .{ .job_label = "cf_recipes#85", .span_spec = "L1▸L2", .input_mb = 920, .output_mb = 710, .rate_mb_s = 210, .progress_pct = 42, .state = .running },
            .{ .job_label = "cf_pantry#86", .span_spec = "L2▸L3", .input_mb = 2400, .output_mb = 1980, .rate_mb_s = 0, .progress_pct = 0, .state = .queued },
        },
    });
}
```

## Reference

From [`src/widget/compaction_queue.zig`](../../src/widget/compaction_queue.zig).

```zig
pub const CompactionQueue = struct {
    title: []const u8 = "Compaction Queue",
    jobs: []const CompactionJobRow = &.{},
    selected: usize = 0,
    boost_requested: ?usize = null,
    show_throughput: bool = true,
    show_sizes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No background compactions active",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_success_style: Style = Style.default.withFg(.green),
    queued_warning_style: Style = Style.default.withFg(.yellow),
    stalled_danger_style: Style = Style.default.withFg(.red).withBold(),
    span_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stalledCount(self: CompactionQueue) usize;

    pub fn totalRateMbPerSec(self: CompactionQueue) u32;

    pub fn takeBoost(self: *CompactionQueue) ?usize;

    pub fn handleKey(self: *CompactionQueue, key: Key) bool;

    pub fn handleMouse(self: *CompactionQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CompactionQueue, area: Rect, buf: *Buffer) void;
};

pub const CompactionJobState = enum {
    running,
    queued,
    write_stalled,
};

pub const CompactionJobRow = struct {
    job_label: []const u8,
    span_spec: []const u8 = "L0▸L1",
    input_mb: u32 = 512,
    output_mb: u32 = 380,
    rate_mb_s: u16 = 145,
    progress_pct: u8 = 60,
    state: CompactionJobState = .running,
};
```
