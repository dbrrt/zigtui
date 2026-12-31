# ArenaInspector

`ArenaInspector`: arena, slab, and pool allocator strip showing chunk
utilization, fragmentation holes, and high-water marks.

![ArenaInspector](../screenshots/arena_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawArenaInspector(s: *Stage) !void {
    try s.widget(zui.dev.ArenaInspector{
        .title = "Allocators: bistro-daemon",
        .chunks = &.{
            .{ .name = "ticket_arena", .kind = .arena, .used_kb = 180, .capacity_kb = 256, .frag_holes = 0, .high_water_kb = 236 },
            .{ .name = "sauce_slab", .kind = .slab, .used_kb = 412, .capacity_kb = 512, .frag_holes = 14, .high_water_kb = 492 },
            .{ .name = "frame_pool", .kind = .pool, .used_kb = 118, .capacity_kb = 128, .frag_holes = 3, .high_water_kb = 126 },
            .{ .name = "menu_scratch", .kind = .arena, .used_kb = 48, .capacity_kb = 128, .frag_holes = 2, .high_water_kb = 96 },
        },
    });
}
```

## Reference

From [`src/widget/arena_inspector.zig`](../../src/widget/arena_inspector.zig).

```zig
pub const ArenaInspector = struct {
    title: []const u8 = "Allocator Inspector",
    chunks: []const ArenaChunkRow = &.{},
    selected: usize = 0,
    compact_requested: ?usize = null,
    show_high_water: bool = true,
    show_holes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No allocator chunks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    frag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_danger_style: Style = Style.default.withFg(.red).withBold(),
    hwm_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: AllocatorChunkKind) []const u8;

    pub fn totalUsedKb(self: ArenaInspector) u64;

    pub fn totalCapacityKb(self: ArenaInspector) u64;

    pub fn takeCompact(self: *ArenaInspector) ?usize;

    pub fn handleKey(self: *ArenaInspector, key: Key) bool;

    pub fn handleMouse(self: *ArenaInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ArenaInspector, area: Rect, buf: *Buffer) void;
};

pub const AllocatorChunkKind = enum {
    arena,
    slab,
    pool,
};

pub const ArenaChunkRow = struct {
    name: []const u8,
    kind: AllocatorChunkKind = .arena,
    used_kb: u32 = 0,
    capacity_kb: u32 = 1,
    frag_holes: u16 = 0,
    high_water_kb: u32 = 0,
};
```
