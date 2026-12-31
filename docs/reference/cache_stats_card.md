# CacheStatsCard

`CacheStatsCard`: build and artifact cache summary showing hit ratio `%`,
saved CPU minutes, remote bandwidth MB/s, and eviction rate per cache tier.

![CacheStatsCard](../screenshots/cache_stats_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCacheStatsCard(s: *Stage) !void {
    try s.widget(zui.dev.CacheStatsCard{
        .cache_name = "Zig CAS Build Cache",
        .endpoint = "s3://bistro-cas",
        .tiers = &.{
            .{ .tier_name = "L1 Local NVMe", .hits = 940, .misses = 60, .saved_cpu_min = 184, .bandwidth_mbps = 2100, .eviction_pct = 4 },
            .{ .tier_name = "L2 LAN Peer", .hits = 310, .misses = 90, .saved_cpu_min = 92, .bandwidth_mbps = 640, .eviction_pct = 11 },
            .{ .tier_name = "L3 S3 Remote", .hits = 140, .misses = 110, .saved_cpu_min = 64, .bandwidth_mbps = 185, .eviction_pct = 28 },
            .{ .tier_name = "Toolchain CAS", .hits = 48, .misses = 2, .saved_cpu_min = 45, .bandwidth_mbps = 520, .eviction_pct = 1 },
        },
    });
}
```

## Reference

From [`src/widget/cache_stats_card.zig`](../../src/widget/cache_stats_card.zig).

```zig
pub const CacheStatsCard = struct {
    cache_name: []const u8 = "Build Artifact Cache",
    endpoint: []const u8 = "s3://build-cas",
    tiers: []const CacheTierMetric = &.{},
    selected: usize = 0,
    prune_requested: ?usize = null,
    show_bandwidth: bool = true,
    show_evictions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No build cache metrics",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    miss_danger_style: Style = Style.default.withFg(.red).withBold(),
    net_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hitRatePct(t: CacheTierMetric) u8;

    pub fn totalSavedCpuMin(self: CacheStatsCard) u64;

    pub fn takePrune(self: *CacheStatsCard) ?usize;

    pub fn handleKey(self: *CacheStatsCard, key: Key) bool;

    pub fn handleMouse(self: *CacheStatsCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CacheStatsCard, area: Rect, buf: *Buffer) void;
};

pub const CacheTierMetric = struct {
    tier_name: []const u8,
    hits: u32 = 0,
    misses: u32 = 0,
    saved_cpu_min: u32 = 0,
    bandwidth_mbps: u16 = 0,
    eviction_pct: u8 = 0,
};
```
