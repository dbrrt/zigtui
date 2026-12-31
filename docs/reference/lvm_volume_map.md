# LvmVolumeMap

`LvmVolumeMap`: Physical Volume -> Volume Group -> Thin Pool -> Logical Volume
capacity and extent allocation map (`pvs`/`vgs`/`lvs`) with fill gauges.

![LvmVolumeMap](../screenshots/lvm_volume_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLvmVolumeMap(s: *Stage) !void {
    try s.widget(zui.sys.LvmVolumeMap{
        .vg_title = "LVM2 Topology: vg_bistro",
        .entities = &.{
            .{ .tier = .vg_group, .entity_name = "vg_bistro", .size_label = "2.0T", .extents_note = "512k", .used_pct = 64 },
            .{ .tier = .thin_pool, .entity_name = "tp_pgdata", .size_label = "1.2T", .extents_note = "307k", .used_pct = 88 },
            .{ .tier = .lv_volume, .entity_name = "lv_backups", .size_label = "400G", .extents_note = "102k", .used_pct = 41 },
        },
    });
}
```

## Reference

From [`src/widget/lvm_volume_map.zig`](../../src/widget/lvm_volume_map.zig).

```zig
pub const LvmVolumeMap = struct {
    vg_title: []const u8 = "LVM2 Topology: vg_bistro",
    entities: []const LvmEntityRow = &.{},
    selected: usize = 0,
    extend_requested: ?usize = null,
    show_extents: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LVM2 volume groups discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    roomy_success_style: Style = Style.default.withFg(.green),
    tight_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tierPrefix(t: LvmTierKind) []const u8;

    pub fn highWaterCount(self: LvmVolumeMap) usize;

    pub fn takeExtend(self: *LvmVolumeMap) ?usize;

    pub fn handleKey(self: *LvmVolumeMap, key: Key) bool;

    pub fn handleMouse(self: *LvmVolumeMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LvmVolumeMap, area: Rect, buf: *Buffer) void;
};

pub const LvmTierKind = enum {
    pv_disk,
    vg_group,
    thin_pool,
    lv_volume,
};

pub const LvmEntityRow = struct {
    tier: LvmTierKind = .lv_volume,
    entity_name: []const u8,
    size_label: []const u8 = "200G",
    extents_note: []const u8 = "51200pe",
    used_pct: u8 = 50,
};
```
