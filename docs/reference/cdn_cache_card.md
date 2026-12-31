# CdnCacheCard

`CdnCacheCard`: edge PoP cache-status breakdown (`HIT`, `STALE`, `MISS`),
hit-ratio progress bar, median TTL badge, and surrogate purge key trigger.

![CdnCacheCard](../screenshots/cdn_cache_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCdnCacheCard(s: *Stage) !void {
    try s.widget(zui.net.CdnCacheCard{
        .zone_title = "CDN Edge: cdn.bistro.paris",
        .pops = &.{
            .{ .pop_code = "CDG", .hit_pct = 95, .stale_pct = 3, .miss_pct = 2, .median_ttl_label = "8h", .surrogate_tag = "menu-v4" },
            .{ .pop_code = "FRA", .hit_pct = 91, .stale_pct = 4, .miss_pct = 5, .median_ttl_label = "6h", .surrogate_tag = "menu-v4" },
            .{ .pop_code = "NRT", .hit_pct = 71, .stale_pct = 9, .miss_pct = 20, .median_ttl_label = "2h", .surrogate_tag = "wine-v2" },
        },
    });
}
```

## Reference

From [`src/widget/cdn_cache_card.zig`](../../src/widget/cdn_cache_card.zig).

```zig
pub const CdnCacheCard = struct {
    zone_title: []const u8 = "CDN Edge: cdn.bistro.paris",
    target_hit_pct: u8 = 85,
    pops: []const CdnPopRow = &.{},
    selected: usize = 0,
    purge_requested: ?usize = null,
    show_ttl: bool = true,
    show_surrogate: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CDN edge PoP metrics",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green),
    miss_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ttl_info_style: Style = Style.default.withFg(.cyan),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn coldPopCount(self: CdnCacheCard) usize;

    pub fn takePurge(self: *CdnCacheCard) ?usize;

    pub fn handleKey(self: *CdnCacheCard, key: Key) bool;

    pub fn handleMouse(self: *CdnCacheCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CdnCacheCard, area: Rect, buf: *Buffer) void;
};

pub const CdnPopRow = struct {
    pop_code: []const u8,
    hit_pct: u8 = 92,
    stale_pct: u8 = 4,
    miss_pct: u8 = 4,
    median_ttl_label: []const u8 = "6h",
    surrogate_tag: []const u8 = "menu-v4",
};
```
