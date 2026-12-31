# ArpNeighborTable

`ArpNeighborTable`: IPv4 ARP and IPv6 NDP neighbor cache showing IP
address, MAC + vendor OUI tag, network interface, and NUD reachability state.

![ArpNeighborTable](../screenshots/arp_neighbor_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawArpNeighborTable(s: *Stage) !void {
    try s.widget(zui.net.ArpNeighborTable{
        .title = "ARP / IPv6 NDP Neighbors",
        .neighbors = &.{
            .{ .ip_addr = "10.44.1.10", .mac_vendor = "dc:a6:32(RPi)", .iface = "eth0", .nud_state = .reachable },
            .{ .ip_addr = "10.44.1.22", .mac_vendor = "f0:9f:c2(Ubnt)", .iface = "eth0", .nud_state = .reachable },
            .{ .ip_addr = "10.44.1.45", .mac_vendor = "00:1b:44(Epson)", .iface = "vlan20", .nud_state = .stale },
        },
    });
}
```

## Reference

From [`src/widget/arp_neighbor_table.zig`](../../src/widget/arp_neighbor_table.zig).

```zig
pub const ArpNeighborTable = struct {
    title: []const u8 = "ARP / IPv6 NDP Neighbors",
    neighbors: []const ArpNeighborRow = &.{},
    selected: usize = 0,
    flush_requested: ?usize = null,
    show_iface: bool = true,
    show_mac: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ARP or NDP neighbors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    reachable_success_style: Style = Style.default.withFg(.green),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    mac_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nudBadge(st: NeighborNudState) []const u8;

    pub fn reachableCount(self: ArpNeighborTable) usize;

    pub fn takeFlush(self: *ArpNeighborTable) ?usize;

    pub fn handleKey(self: *ArpNeighborTable, key: Key) bool;

    pub fn handleMouse(self: *ArpNeighborTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ArpNeighborTable, area: Rect, buf: *Buffer) void;
};

pub const NeighborNudState = enum {
    reachable,
    stale,
    delay_probe,
    incomplete_failed,
};

pub const ArpNeighborRow = struct {
    ip_addr: []const u8,
    mac_vendor: []const u8,
    iface: []const u8 = "eth0",
    nud_state: NeighborNudState = .reachable,
};
```
