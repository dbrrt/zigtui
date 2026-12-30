# VolumeProfile

`VolumeProfile`: horizontal price-level volume histogram (`VPVR`) splitting
buy/sell volume and marking Point of Control (`POC`) and `70%` Value Area.

![VolumeProfile](../screenshots/volume_profile.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVolumeProfile(s: *Stage) !void {
    try s.widget(zui.charts.VolumeProfile{
        .title = "Arabica Futures VPVR",
        .selected = 3,
        .nodes = &.{
            .{ .price = 248, .buy_vol = 12, .sell_vol = 10 },
            .{ .price = 246, .buy_vol = 24, .sell_vol = 18 },
            .{ .price = 244, .buy_vol = 42, .sell_vol = 31 },
            .{ .price = 242, .buy_vol = 68, .sell_vol = 44 },
            .{ .price = 240, .buy_vol = 46, .sell_vol = 36 },
            .{ .price = 238, .buy_vol = 28, .sell_vol = 22 },
            .{ .price = 236, .buy_vol = 14, .sell_vol = 11 },
        },
    });
}
```

## Reference

From [`src/widget/volume_profile.zig`](../../src/widget/volume_profile.zig).

```zig
pub const VolumeProfile = struct {
    title: []const u8 = "Volume Profile",
    /// Price bins ordered high-to-low (or any order; rendered in slice order top-to-bottom).
    nodes: []const VolumeNode = &.{},
    value_area_pct: f64 = 0.70,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No volume",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    buy_success_style: Style = Style.default.withFg(.green),
    sell_danger_style: Style = Style.default.withFg(.red),
    poc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    outside_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nodeVolume(node: VolumeNode) f64;

    /// Index of the highest-volume Point of Control (`POC`) bin.
    pub fn pocIndex(self: VolumeProfile) usize;

    /// Inclusive `[lo_idx, hi_idx]` index bounds covering `value_area_pct` around `POC`.
    pub fn valueAreaBounds(self: VolumeProfile) [2]usize;

    pub fn handleKey(self: *VolumeProfile, key: Key) bool;

    pub fn handleMouse(self: *VolumeProfile, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VolumeProfile, area: Rect, buf: *Buffer) void;
};

pub const VolumeNode = struct {
    price: f64,
    buy_vol: f64,
    sell_vol: f64 = 0,
};
```
