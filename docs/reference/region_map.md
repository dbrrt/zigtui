# RegionMap

`RegionMap`: multi-region health and latency matrix across cloud zones with
traffic share bars, primary/failover markers, and failover trigger (`f`).

![RegionMap](../screenshots/region_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRegionMap(s: *Stage) !void {
    try s.widget(zui.ops.RegionMap{
        .title = "pos edge regions",
        .selected = 0,
        .zones = &.{
            .{ .code = "ap-ne-1", .label = "tokyo", .health = .healthy, .latency_ms = 12, .traffic_pct = 62, .primary = true },
            .{ .code = "ap-ne-3", .label = "osaka", .health = .healthy, .latency_ms = 19, .traffic_pct = 28, .failover = true },
            .{ .code = "us-w-2", .label = "oregon", .health = .degraded, .latency_ms = 164, .traffic_pct = 10 },
            .{ .code = "eu-c-1", .label = "frankfurt", .health = .down, .latency_ms = 0, .traffic_pct = 0 },
        },
    });
}
```

## Reference

From [`src/widget/region_map.zig`](../../src/widget/region_map.zig).

```zig
pub const RegionMap = struct {
    title: []const u8 = "regions",
    zones: []const RegionZone = &.{},
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    failover_target: ?usize = null,
    empty_text: []const u8 = "No cloud regions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Zone index requested as failover target via `f`/Enter or double-click, once.
    pub fn takeFailoverRequest(self: *RegionMap) ?usize;

    pub fn handleKey(self: *RegionMap, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *RegionMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RegionMap, area: Rect, buf: *Buffer) void;
};

pub const RegionHealth = enum { healthy, degraded, down };

pub const RegionZone = struct {
    code: []const u8,
    label: []const u8 = "",
    health: RegionHealth = .healthy,
    latency_ms: u32 = 0,
    traffic_pct: f32 = 0,
    primary: bool = false,
    failover: bool = false,
};
```
