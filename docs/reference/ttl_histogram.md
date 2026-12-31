# TtlHistogram

`TtlHistogram`: keyspace expiration distribution buckets alongside eviction
rate, expired keys/s, and maxmemory eviction policy badge.

![TtlHistogram](../screenshots/ttl_histogram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTtlHistogram(s: *Stage) !void {
    try s.widget(zui.db.TtlHistogram{
        .cache_title = "TTL: redis-bistro",
        .eviction_policy = "allkeys-lru",
        .expired_per_sec = 1840,
        .evicted_per_sec = 12,
        .buckets = &.{
            .{ .window_label = "< 5m (carts)", .keys_count_label = "610k", .share_pct = 52 },
            .{ .window_label = "5m..2h (tabs)", .keys_count_label = "350k", .share_pct = 30 },
            .{ .window_label = "no TTL (menus)", .keys_count_label = "210k", .share_pct = 18, .no_expiry = true },
        },
    });
}
```

## Reference

From [`src/widget/ttl_histogram.zig`](../../src/widget/ttl_histogram.zig).

```zig
pub const TtlHistogram = struct {
    cache_title: []const u8 = "TTL Histogram: redis-session",
    eviction_policy: []const u8 = "allkeys-lru",
    expired_per_sec: u32 = 1840,
    evicted_per_sec: u32 = 0,
    buckets: []const TtlBucketRow = &.{},
    selected: usize = 0,
    scan_requested: ?usize = null,
    show_key_counts: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No TTL buckets sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ttl_success_style: Style = Style.default.withFg(.green),
    persistent_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    eviction_danger_style: Style = Style.default.withFg(.red).withBold(),
    policy_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn persistentSharePct(self: TtlHistogram) u8;

    pub fn takeScan(self: *TtlHistogram) ?usize;

    pub fn handleKey(self: *TtlHistogram, key: Key) bool;

    pub fn handleMouse(self: *TtlHistogram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TtlHistogram, area: Rect, buf: *Buffer) void;
};

pub const TtlBucketRow = struct {
    window_label: []const u8,
    keys_count_label: []const u8 = "420k",
    share_pct: u8 = 25,
    no_expiry: bool = false,
};
```
