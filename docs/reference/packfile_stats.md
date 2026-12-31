# PackfileStats

`PackfileStats`: `.git/objects/pack` analyzer charting loose vs packed
objects, delta chain depths, and `git gc` savings estimate.

![PackfileStats](../screenshots/packfile_stats.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPackfileStats(s: *Stage) !void {
    try s.widget(zui.git.PackfileStats{
        .title = ".git/objects/pack",
        .packed_objects = 18420,
        .loose_objects = 1580,
        .pack_size_mb = 42,
        .gc_savings_mb = 9,
        .delta_bins = &.{
            .{ .depth_label = "depth 0 (base)", .object_count = 6450, .share_pct = 35 },
            .{ .depth_label = "depth 1..4", .object_count = 7360, .share_pct = 40 },
            .{ .depth_label = "depth 5..16", .object_count = 3680, .share_pct = 20 },
            .{ .depth_label = "depth 17..50", .object_count = 930, .share_pct = 5 },
        },
    });
}
```

## Reference

From [`src/widget/packfile_stats.zig`](../../src/widget/packfile_stats.zig).

```zig
pub const PackfileStats = struct {
    title: []const u8 = ".git/objects/pack",
    packed_objects: u32 = 0,
    loose_objects: u32 = 0,
    pack_size_mb: u32 = 0,
    gc_savings_mb: u32 = 0,
    delta_bins: []const DeltaDepthBin = &.{},
    selected: usize = 0,
    gc_requested: bool = false,
    show_gc_estimate: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    packed_success_style: Style = Style.default.withFg(.green).withBold(),
    loose_warning_style: Style = Style.default.withFg(.yellow),
    gc_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    bar_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn packedPct(self: PackfileStats) u8;

    pub fn takeGc(self: *PackfileStats) bool;

    pub fn handleKey(self: *PackfileStats, key: Key) bool;

    pub fn handleMouse(self: *PackfileStats, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PackfileStats, area: Rect, buf: *Buffer) void;
};

pub const DeltaDepthBin = struct {
    depth_label: []const u8,
    object_count: u32 = 0,
    share_pct: u8 = 0,
};
```
