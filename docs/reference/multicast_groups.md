# MulticastGroups

`MulticastGroups`: joined IGMPv3/MLDv2/PIM-SSM multicast group memberships
table showing group address, source filter, interface, and stream bitrate.

![MulticastGroups](../screenshots/multicast_groups.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMulticastGroups(s: *Stage) !void {
    try s.widget(zui.net.MulticastGroups{
        .title = "IGMP / MLD Multicast Groups",
        .groups = &.{
            .{ .group_addr = "239.44.1.10", .source_addr = "10.44.1.5", .iface = "vlan10", .proto = .pim_ssm, .bitrate_kbps = 1_280, .subscribers = 6 },
            .{ .group_addr = "239.44.2.40", .source_addr = "10.44.2.8", .iface = "vlan20", .proto = .igmp_v3, .bitrate_kbps = 420, .subscribers = 4 },
            .{ .group_addr = "ff02::fb", .source_addr = "*", .iface = "eth0", .proto = .mld_v2, .bitrate_kbps = 14, .subscribers = 12 },
        },
    });
}
```

## Reference

From [`src/widget/multicast_groups.zig`](../../src/widget/multicast_groups.zig).

```zig
pub const MulticastGroups = struct {
    title: []const u8 = "IGMP / MLD Multicast Groups",
    groups: []const MulticastGroupRow = &.{},
    selected: usize = 0,
    leave_requested: ?usize = null,
    show_sources: bool = true,
    show_bitrates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active multicast memberships",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    idle_warning_style: Style = Style.default.withFg(.yellow),
    iface_info_style: Style = Style.default.withFg(.cyan),
    proto_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoBadge(p: McastProtocolKind) []const u8;

    pub fn totalBitrateKbps(self: MulticastGroups) u64;

    pub fn takeLeave(self: *MulticastGroups) ?usize;

    pub fn handleKey(self: *MulticastGroups, key: Key) bool;

    pub fn handleMouse(self: *MulticastGroups, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MulticastGroups, area: Rect, buf: *Buffer) void;
};

pub const McastProtocolKind = enum {
    igmp_v3,
    mld_v2,
    pim_ssm,
};

pub const MulticastGroupRow = struct {
    group_addr: []const u8,
    source_addr: []const u8 = "*",
    iface: []const u8 = "eth0",
    proto: McastProtocolKind = .igmp_v3,
    bitrate_kbps: u32 = 0,
    subscribers: u16 = 1,
};
```
