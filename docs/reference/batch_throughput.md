# BatchThroughput

`BatchThroughput`: continuous-batching monitor plotting concurrent in-flight
sequences against aggregate generation `tok/s`.

![BatchThroughput](../screenshots/batch_throughput.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBatchThroughput(s: *Stage) !void {
    try s.widget(zui.ai.BatchThroughput{
        .title = "Continuous Batching",
        .selected = 4,
        .samples = &.{
            .{ .concurrent_seqs = 4, .aggregate_tps = 340.0 },
            .{ .concurrent_seqs = 8, .aggregate_tps = 660.0 },
            .{ .concurrent_seqs = 16, .aggregate_tps = 1180.0 },
            .{ .concurrent_seqs = 24, .aggregate_tps = 1620.0 },
            .{ .concurrent_seqs = 32, .aggregate_tps = 1980.0 },
            .{ .concurrent_seqs = 40, .aggregate_tps = 2140.0 },
            .{ .concurrent_seqs = 48, .aggregate_tps = 2010.0 },
            .{ .concurrent_seqs = 64, .aggregate_tps = 1820.0 },
        },
    });
}
```

## Reference

From [`src/widget/batch_throughput.zig`](../../src/widget/batch_throughput.zig).

```zig
pub const BatchThroughput = struct {
    title: []const u8 = "Continuous Batching",
    samples: []const ThroughputSample = &.{},
    selected: usize = 0,
    show_seqs: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No batch throughput samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tps_success_style: Style = Style.default.withFg(.green),
    seq_info_style: Style = Style.default.withFg(.cyan),
    peak_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    pub fn peakIndex(self: BatchThroughput) ?usize;

    pub fn peakTps(self: BatchThroughput) f64;

    pub fn handleKey(self: *BatchThroughput, key: Key) bool;

    pub fn handleMouse(self: *BatchThroughput, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BatchThroughput, area: Rect, buf: *Buffer) void;
};

pub const ThroughputSample = struct {
    concurrent_seqs: u16,
    aggregate_tps: f64,
};
```
