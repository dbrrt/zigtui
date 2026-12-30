# VoronoiMap

`VoronoiMap`: nearest-seed 2D plane tessellation shaded by region metric
with Voronoi cell borders and seed markers.

![VoronoiMap](../screenshots/voronoi_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVoronoiMap(s: *Stage) !void {
    try s.widget(zui.charts.VoronoiMap{
        .title = "Delivery Kitchens (m)",
        .selected = 2,
        .seeds = &.{
            .{ .label = "SoHo", .x = 2.0, .y = 6.5, .metric = 16 },
            .{ .label = "Midtown", .x = 5.5, .y = 8.2, .metric = 29 },
            .{ .label = "Chelsea", .x = 1.8, .y = 2.4, .metric = 22 },
            .{ .label = "Village", .x = 6.2, .y = 4.0, .metric = 19 },
            .{ .label = "Brooklyn", .x = 8.8, .y = 1.8, .metric = 34 },
        },
    });
}
```

## Reference

From [`src/widget/voronoi_map.zig`](../../src/widget/voronoi_map.zig).

```zig
pub const VoronoiMap = struct {
    title: []const u8 = "Voronoi Map",
    seeds: []const VoronoiSeed = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No seeds",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow),
    peak_danger_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *VoronoiMap, key: Key) bool;

    pub fn handleMouse(self: *VoronoiMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VoronoiMap, area: Rect, buf: *Buffer) void;
};

pub const VoronoiSeed = struct {
    label: []const u8,
    x: f64,
    y: f64,
    metric: f64,
};
```
