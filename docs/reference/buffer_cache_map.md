# BufferCacheMap

`BufferCacheMap`: shared buffer-pool breakdown showing dirty pages, pinned
count, cache hit ratio `%`, and top cached relations.

![BufferCacheMap](../screenshots/buffer_cache_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBufferCacheMap(s: *Stage) !void {
    try s.widget(zui.db.BufferCacheMap{
        .pool_title = "Buffers: pg-recipes (16G)",
        .hit_ratio_bp = 9964,
        .relations = &.{
            .{ .relation_name = "orders_pkey", .cached_mb = 3840, .dirty_pct = 9, .pinned_buffers = 18 },
            .{ .relation_name = "kitchen_tickets", .cached_mb = 2610, .dirty_pct = 24, .pinned_buffers = 7 },
            .{ .relation_name = "menu_items_idx", .cached_mb = 1920, .dirty_pct = 2, .pinned_buffers = 4 },
            .{ .relation_name = "stock_ledger", .cached_mb = 1450, .dirty_pct = 15, .pinned_buffers = 3 },
        },
    });
}
```

## Reference

From [`src/widget/buffer_cache_map.zig`](../../src/widget/buffer_cache_map.zig).

```zig
pub const BufferCacheMap = struct {
    pool_title: []const u8 = "Shared Buffers (16 GiB)",
    hit_ratio_bp: u16 = 9940,
    relations: []const CachedRelationRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_dirty_pct: bool = true,
    show_pinned: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cached relations sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cold_danger_style: Style = Style.default.withFg(.red).withBold(),
    rel_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCachedMb(self: BufferCacheMap) u64;

    pub fn takeInspect(self: *BufferCacheMap) ?usize;

    pub fn handleKey(self: *BufferCacheMap, key: Key) bool;

    pub fn handleMouse(self: *BufferCacheMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BufferCacheMap, area: Rect, buf: *Buffer) void;
};

pub const CachedRelationRow = struct {
    relation_name: []const u8,
    cached_mb: u32 = 512,
    dirty_pct: u8 = 4,
    pinned_buffers: u16 = 2,
};
```
