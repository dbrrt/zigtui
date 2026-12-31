# SlabTopTable

`SlabTopTable`: kernel SLUB/slab allocator cache table (`/proc/slabinfo`)
ranked by active objects, total cache footprint `KiB`, and packing `%`.

![SlabTopTable](../screenshots/slab_top_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSlabTopTable(s: *Stage) !void {
    try s.widget(zui.sys.SlabTopTable{
        .title = "SLUB Caches (/proc/slabinfo)",
        .caches = &.{
            .{ .cache_name = "dentry", .active_objs = 214000, .obj_size_bytes = 192, .cache_kib = 40125, .use_pct = 96, .reclaimable = true },
            .{ .cache_name = "ext4_inode_cache", .active_objs = 48200, .obj_size_bytes = 1096, .cache_kib = 51600, .use_pct = 94, .reclaimable = true },
            .{ .cache_name = "kmalloc-2k", .active_objs = 6200, .obj_size_bytes = 2048, .cache_kib = 18400, .use_pct = 68, .reclaimable = false },
        },
    });
}
```

## Reference

From [`src/widget/slab_top_table.zig`](../../src/widget/slab_top_table.zig).

```zig
pub const SlabTopTable = struct {
    title: []const u8 = "Kernel SLUB Caches (/proc/slabinfo)",
    caches: []const SlabCacheRow = &.{},
    selected: usize = 0,
    shrink_requested: ?usize = null,
    show_obj_sizes: bool = true,
    show_use_pct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No kernel slab caches sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dense_success_style: Style = Style.default.withFg(.green),
    frag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bloat_danger_style: Style = Style.default.withFg(.red).withBold(),
    kib_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalSlabKib(self: SlabTopTable) u64;

    pub fn takeShrink(self: *SlabTopTable) ?usize;

    pub fn handleKey(self: *SlabTopTable, key: Key) bool;

    pub fn handleMouse(self: *SlabTopTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SlabTopTable, area: Rect, buf: *Buffer) void;
};

pub const SlabCacheRow = struct {
    cache_name: []const u8,
    active_objs: u32 = 0,
    obj_size_bytes: u16 = 192,
    cache_kib: u32 = 0,
    use_pct: u8 = 95,
    reclaimable: bool = true,
};
```
