# RoutingTable

`RoutingTable`: kernel and VRF RIB/FIB routing table (`destination`,
`gateway`, `iface`, `metric`, `proto`) with longest-prefix-match (LPM) highlight.

![RoutingTable](../screenshots/routing_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRoutingTable(s: *Stage) !void {
    try s.widget(zui.net.RoutingTable{
        .vrf_title = "RIB/FIB: vrf-bistro (LPM 10.44.8.12)",
        .routes = &.{
            .{ .prefix_cidr = "10.44.8.0/24", .gateway = "10.44.0.2", .iface = "wg0", .metric = 20, .proto = .wireguard, .lpm_matched = true },
            .{ .prefix_cidr = "10.44.0.0/16", .gateway = "direct", .iface = "eth0", .metric = 10, .proto = .connected },
            .{ .prefix_cidr = "0.0.0.0/0", .gateway = "198.51.100.1", .iface = "wan0", .metric = 100, .proto = .bgp },
        },
    });
}
```

## Reference

From [`src/widget/routing_table.zig`](../../src/widget/routing_table.zig).

```zig
pub const RoutingTable = struct {
    vrf_title: []const u8 = "RIB/FIB: vrf-bistro",
    routes: []const FibRouteRow = &.{},
    selected: usize = 0,
    probe_requested: ?usize = null,
    show_metrics: bool = true,
    show_proto: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No routes in FIB table",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lpm_success_style: Style = Style.default.withFg(.green).withBold(),
    gateway_info_style: Style = Style.default.withFg(.cyan),
    proto_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoTag(p: RouteOriginProto) []const u8;

    pub fn matchedRouteCount(self: RoutingTable) usize;

    pub fn takeProbe(self: *RoutingTable) ?usize;

    pub fn handleKey(self: *RoutingTable, key: Key) bool;

    pub fn handleMouse(self: *RoutingTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RoutingTable, area: Rect, buf: *Buffer) void;
};

pub const RouteOriginProto = enum {
    connected,
    static_route,
    bgp,
    ospf,
    wireguard,
};

pub const FibRouteRow = struct {
    prefix_cidr: []const u8,
    gateway: []const u8 = "direct",
    iface: []const u8 = "eth0",
    metric: u16 = 100,
    proto: RouteOriginProto = .static_route,
    lpm_matched: bool = false,
};
```
