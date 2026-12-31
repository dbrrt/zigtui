# BgpPeersList

`BgpPeersList`: BGP neighbor sessions table displaying remote ASN, FSM
state (`Established`), received/advertised prefix counts, and session uptime.

![BgpPeersList](../screenshots/bgp_peers_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBgpPeersList(s: *Stage) !void {
    try s.widget(zui.net.BgpPeersList{
        .router_title = "BGP Neighbors (AS65042)",
        .peers = &.{
            .{ .neighbor_ip = "198.51.100.1", .remote_asn = 64512, .state = .established, .pfx_rx = 420, .pfx_tx = 12, .uptime_label = "21d04h" },
            .{ .neighbor_ip = "198.51.100.5", .remote_asn = 64515, .state = .established, .pfx_rx = 185, .pfx_tx = 12, .uptime_label = "09d17h" },
            .{ .neighbor_ip = "198.51.100.9", .remote_asn = 64519, .state = .active_retry, .pfx_rx = 0, .pfx_tx = 0, .uptime_label = "00m19s" },
        },
    });
}
```

## Reference

From [`src/widget/bgp_peers_list.zig`](../../src/widget/bgp_peers_list.zig).

```zig
pub const BgpPeersList = struct {
    router_title: []const u8 = "BGP Neighbors (AS65042)",
    peers: []const BgpNeighborRow = &.{},
    selected: usize = 0,
    reset_requested: ?usize = null,
    show_prefixes: bool = true,
    show_uptime: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No BGP neighbor sessions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    established_success_style: Style = Style.default.withFg(.green).withBold(),
    retry_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    asn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: BgpSessionState) []const u8;

    pub fn establishedCount(self: BgpPeersList) usize;

    pub fn takeReset(self: *BgpPeersList) ?usize;

    pub fn handleKey(self: *BgpPeersList, key: Key) bool;

    pub fn handleMouse(self: *BgpPeersList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BgpPeersList, area: Rect, buf: *Buffer) void;
};

pub const BgpSessionState = enum {
    established,
    active_retry,
    open_sent,
    idle_admin,
};

pub const BgpNeighborRow = struct {
    neighbor_ip: []const u8,
    remote_asn: u32,
    state: BgpSessionState = .established,
    pfx_rx: u32 = 0,
    pfx_tx: u32 = 0,
    uptime_label: []const u8 = "14d08h",
};
```
