# WireguardPeers

`WireguardPeers`: WireGuard VPN tunnel peers card displaying public-key
prefix, allowed CIDRs, latest handshake age, and RX/TX MiB counters.

![WireguardPeers](../screenshots/wireguard_peers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWireguardPeers(s: *Stage) !void {
    try s.widget(zui.net.WireguardPeers{
        .interface_title = "wg0: bistro-mesh (:51820)",
        .peers = &.{
            .{ .peer_alias = "lyon-cellar", .pubkey_short = "xK9a..2P", .allowed_ips = "10.44.2.0/24", .handshake_age_s = 38, .rx_mib = 142, .tx_mib = 89 },
            .{ .peer_alias = "paris-pos", .pubkey_short = "vH2c..9R", .allowed_ips = "10.44.8.0/24", .handshake_age_s = 61, .rx_mib = 310, .tx_mib = 204 },
            .{ .peer_alias = "roastery-van", .pubkey_short = "mQ4e..8L", .allowed_ips = "10.44.9.2/32", .handshake_age_s = 410, .rx_mib = 12, .tx_mib = 4 },
        },
    });
}
```

## Reference

From [`src/widget/wireguard_peers.zig`](../../src/widget/wireguard_peers.zig).

```zig
pub const WireguardPeers = struct {
    interface_title: []const u8 = "wg0: bistro-mesh (:51820)",
    stale_handshake_s: u32 = 180,
    peers: []const WgPeerEntry = &.{},
    selected: usize = 0,
    rekey_requested: ?usize = null,
    show_traffic: bool = true,
    show_pubkeys: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No WireGuard tunnel peers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_success_style: Style = Style.default.withFg(.green),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ip_info_style: Style = Style.default.withFg(.cyan),
    key_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stalePeerCount(self: WireguardPeers) usize;

    pub fn takeRekey(self: *WireguardPeers) ?usize;

    pub fn handleKey(self: *WireguardPeers, key: Key) bool;

    pub fn handleMouse(self: *WireguardPeers, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WireguardPeers, area: Rect, buf: *Buffer) void;
};

pub const WgPeerEntry = struct {
    peer_alias: []const u8,
    pubkey_short: []const u8,
    allowed_ips: []const u8,
    handshake_age_s: u32 = 24,
    rx_mib: u32 = 0,
    tx_mib: u32 = 0,
};
```
