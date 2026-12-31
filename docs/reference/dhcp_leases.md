# DhcpLeases

`DhcpLeases`: active DHCP pool leases table displaying client IP, hostname,
MAC suffix, remaining lease progress bar, and static-reservation pin flag.

![DhcpLeases](../screenshots/dhcp_leases.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDhcpLeases(s: *Stage) !void {
    try s.widget(zui.net.DhcpLeases{
        .pool_title = "DHCP Pool: vlan20-pos",
        .leases = &.{
            .{ .ip_addr = "10.44.20.11", .hostname = "kds-expo-01", .mac_short = "..a4:18", .remaining_pct = 100, .static_pinned = true },
            .{ .ip_addr = "10.44.20.29", .hostname = "bar-receipt", .mac_short = "..81:f0", .remaining_pct = 68, .remaining_label = "16h" },
            .{ .ip_addr = "10.44.20.64", .hostname = "sommelier-pad", .mac_short = "..c9:02", .remaining_pct = 10, .remaining_label = "14m" },
        },
    });
}
```

## Reference

From [`src/widget/dhcp_leases.zig`](../../src/widget/dhcp_leases.zig).

```zig
pub const DhcpLeases = struct {
    pool_title: []const u8 = "DHCP Pool: vlan20-pos",
    expiring_warn_pct: u8 = 15,
    leases: []const DhcpLeaseEntry = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_mac: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active DHCP pool leases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pinned_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    ip_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pinnedLeaseCount(self: DhcpLeases) usize;

    pub fn takePin(self: *DhcpLeases) ?usize;

    pub fn handleKey(self: *DhcpLeases, key: Key) bool;

    pub fn handleMouse(self: *DhcpLeases, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DhcpLeases, area: Rect, buf: *Buffer) void;
};

pub const DhcpLeaseEntry = struct {
    ip_addr: []const u8,
    hostname: []const u8,
    mac_short: []const u8,
    remaining_pct: u8 = 75,
    remaining_label: []const u8 = "18h",
    static_pinned: bool = false,
};
```
