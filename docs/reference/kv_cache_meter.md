# KvCacheMeter

`KvCacheMeter`: paged-attention KV block utilization bar displaying
prefix-cached vs active sequence blocks, preempted requests, and hit rate.

![KvCacheMeter](../screenshots/kv_cache_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKvCacheMeter(s: *Stage) !void {
    try s.widget(zui.ai.KvCacheMeter{
        .title = "Paged KV Cache",
        .used_blocks = 1536,
        .cached_prefix_blocks = 640,
        .total_blocks = 2048,
        .active_sequences = 28,
        .preempted_requests = 2,
        .prefix_hit_rate = 0.74,
    });
}
```

## Reference

From [`src/widget/kv_cache_meter.zig`](../../src/widget/kv_cache_meter.zig).

```zig
pub const KvCacheMeter = struct {
    title: []const u8 = "Paged KV Cache",
    used_blocks: u32 = 0,
    cached_prefix_blocks: u32 = 0,
    total_blocks: u32 = 1024,
    active_sequences: u16 = 0,
    preempted_requests: u16 = 0,
    prefix_hit_rate: f64 = 0.0,
    show_stats: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    prefix_success_style: Style = Style.default.withFg(.green).withBold(),
    pressure_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    preempt_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn utilizationPct(self: KvCacheMeter) u32;

    pub fn freeBlocks(self: KvCacheMeter) u32;

    pub fn handleKey(self: *KvCacheMeter, key: Key) bool;

    pub fn handleMouse(self: *KvCacheMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KvCacheMeter, area: Rect, buf: *Buffer) void;
};
```
