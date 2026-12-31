# TrafficSplitBar

`TrafficSplitBar`: weighted routing proportion slider/bar (`90% stable /
10% canary / shadow`) with live RPS readout and step adjustment keys.

![TrafficSplitBar](../screenshots/traffic_split_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTrafficSplitBar(s: *Stage) !void {
    try s.widget(zui.ops.TrafficSplitBar{
        .route_name = "Route: api.bistro.io/orders",
        .stable_label = "stable v2.8",
        .canary_label = "canary v2.9",
        .canary_weight_pct = 20,
        .shadow_weight_pct = 5,
        .total_rps = 2450,
    });
}
```

## Reference

From [`src/widget/traffic_split_bar.zig`](../../src/widget/traffic_split_bar.zig).

```zig
pub const TrafficSplitBar = struct {
    route_name: []const u8 = "Ingress: api.bistro.io/orders",
    stable_label: []const u8 = "stable v2.8",
    canary_label: []const u8 = "canary v2.9",
    canary_weight_pct: u8 = 15,
    shadow_weight_pct: u8 = 5,
    step_pct: u8 = 5,
    total_rps: u32 = 2400,
    apply_requested: bool = false,
    show_rps: bool = true,
    show_shadow: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green).withBold(),
    canary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    shadow_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn clampedCanaryPct(self: TrafficSplitBar) u8;

    pub fn stableWeightPct(self: TrafficSplitBar) u8;

    pub fn canaryRps(self: TrafficSplitBar) u32;

    pub fn takeApply(self: *TrafficSplitBar) bool;

    pub fn handleKey(self: *TrafficSplitBar, key: Key) bool;

    pub fn handleMouse(self: *TrafficSplitBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TrafficSplitBar, area: Rect, buf: *Buffer) void;
};
```
