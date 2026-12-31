# DisplayTopology

`DisplayTopology`: connected monitor outputs (`DRM`/`KMS`/compositor)
showing resolution, refresh Hz, HiDPI scale, rotation, and primary badge.

![DisplayTopology](../screenshots/display_topology.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDisplayTopology(s: *Stage) !void {
    try s.widget(zui.sys.DisplayTopology{
        .title = "Pass & KDS Wall Outputs",
        .outputs = &.{
            .{ .connector = "DP-1", .resolution = "3840x2160", .refresh_hz = 120, .scale_pct = 200, .primary = true },
            .{ .connector = "HDMI-A-1", .resolution = "1920x1080", .refresh_hz = 60, .scale_pct = 100, .rotation = .right_90 },
            .{ .connector = "HDMI-A-2", .resolution = "2560x1440", .refresh_hz = 75, .scale_pct = 125 },
        },
    });
}
```

## Reference

From [`src/widget/display_topology.zig`](../../src/widget/display_topology.zig).

```zig
pub const DisplayTopology = struct {
    title: []const u8 = "Display Outputs (DRM/KMS)",
    outputs: []const DisplayOutputRow = &.{},
    selected: usize = 0,
    make_primary_requested: ?usize = null,
    show_scale_rot: bool = true,
    show_refresh: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No display outputs connected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    disabled_muted_style: Style = Style.default.withDim(),
    scale_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rotationTag(r: DisplayRotation) []const u8;

    pub fn activeCount(self: DisplayTopology) usize;

    pub fn takeMakePrimary(self: *DisplayTopology) ?usize;

    pub fn handleKey(self: *DisplayTopology, key: Key) bool;

    pub fn handleMouse(self: *DisplayTopology, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DisplayTopology, area: Rect, buf: *Buffer) void;
};

pub const DisplayRotation = enum {
    normal_0,
    right_90,
    inverted_180,
    left_270,
};

pub const DisplayOutputRow = struct {
    connector: []const u8,
    resolution: []const u8,
    refresh_hz: u16 = 60,
    scale_pct: u16 = 100,
    rotation: DisplayRotation = .normal_0,
    primary: bool = false,
    enabled: bool = true,
};
```
