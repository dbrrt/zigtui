# CacheTierMeter

`CacheTierMeter`: multi-tier `L1 RAM` / `L2 NVMe` / `L3 Object` read-hit
waterfall showing hit share `%`, p95 latency, and origin-miss spillover.

![CacheTierMeter](../screenshots/cache_tier_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCacheTierMeter(s: *Stage) !void {
    try s.widget(zui.db.CacheTierMeter{
        .title = "Cache Waterfall: recipe-blobs",
        .total_reads_per_sec = 64_200,
        .tiers = &.{
            .{ .tier_name = "L1 DRAM", .served_pct = 74, .p95_latency_label = "0.2ms", .capacity_label = "16GB" },
            .{ .tier_name = "L2 NVMe", .served_pct = 21, .p95_latency_label = "1.4ms", .capacity_label = "512GB" },
            .{ .tier_name = "L3 S3 Origin", .served_pct = 5, .p95_latency_label = "38ms", .capacity_label = "bucket", .is_origin_miss = true },
        },
    });
}
```

## Reference

From [`src/widget/cache_tier_meter.zig`](../../src/widget/cache_tier_meter.zig).

```zig
pub const CacheTierMeter = struct {
    title: []const u8 = "Cache Waterfall: recipe-blobs",
    total_reads_per_sec: u32 = 64_200,
    tiers: []const CacheTierRow = &.{},
    selected: usize = 0,
    warm_requested: ?usize = null,
    show_latency: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cache tiers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    l1_success_style: Style = Style.default.withFg(.green).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan),
    origin_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cachedHitPct(self: CacheTierMeter) u8;

    pub fn takeWarm(self: *CacheTierMeter) ?usize;

    pub fn handleKey(self: *CacheTierMeter, key: Key) bool;

    pub fn handleMouse(self: *CacheTierMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CacheTierMeter, area: Rect, buf: *Buffer) void;
};

pub const CacheTierRow = struct {
    tier_name: []const u8,
    served_pct: u8 = 50,
    p95_latency_label: []const u8 = "0.3ms",
    capacity_label: []const u8 = "32GB",
    is_origin_miss: bool = false,
};
```
