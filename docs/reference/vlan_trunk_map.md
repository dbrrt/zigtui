# VlanTrunkMap

`VlanTrunkMap`: switch port-by-VLAN 802.1Q tagging matrix (`U` untagged,
`T` tagged trunk, `✕` STP blocked, `.` non-member) with link-speed and PVID badges.

![VlanTrunkMap](../screenshots/vlan_trunk_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVlanTrunkMap(s: *Stage) !void {
    try s.widget(zui.net.VlanTrunkMap{
        .switch_title = "VLAN Trunk Map: sw-bistro-01",
        .vlan_ids = .{ 10, 20, 30, 99 },
        .ports = &.{
            .{ .port_name = "ge-0/0/1(core)", .speed_badge = "10G", .pvid = 10, .vlan_cells = .{ .untagged_pvid, .tagged_trunk, .tagged_trunk, .tagged_trunk } },
            .{ .port_name = "ge-0/0/4(ap6e)", .speed_badge = "2.5G", .pvid = 20, .vlan_cells = .{ .not_member, .untagged_pvid, .tagged_trunk, .not_member } },
            .{ .port_name = "ge-0/0/8(ring)", .speed_badge = "1G", .pvid = 99, .vlan_cells = .{ .not_member, .stp_blocked, .not_member, .untagged_pvid } },
        },
    });
}
```

## Reference

From [`src/widget/vlan_trunk_map.zig`](../../src/widget/vlan_trunk_map.zig).

```zig
pub const VlanTrunkMap = struct {
    switch_title: []const u8 = "VLAN Trunk Map: sw-bistro-01",
    vlan_ids: [4]u16 = .{ 10, 20, 30, 99 },
    ports: []const SwitchPortVlanRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_speed: bool = true,
    show_pvid: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No switch trunk ports configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    untagged_success_style: Style = Style.default.withFg(.green).withBold(),
    tagged_info_style: Style = Style.default.withFg(.cyan).withBold(),
    blocked_danger_style: Style = Style.default.withFg(.red).withBold(),
    speed_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeCell(m: VlanTagMode) []const u8;

    pub fn blockedPortCount(self: VlanTrunkMap) usize;

    pub fn takeEdit(self: *VlanTrunkMap) ?usize;

    pub fn handleKey(self: *VlanTrunkMap, key: Key) bool;

    pub fn handleMouse(self: *VlanTrunkMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VlanTrunkMap, area: Rect, buf: *Buffer) void;
};

pub const VlanTagMode = enum {
    untagged_pvid,
    tagged_trunk,
    stp_blocked,
    not_member,
};

pub const SwitchPortVlanRow = struct {
    port_name: []const u8,
    speed_badge: []const u8 = "1G",
    pvid: u16 = 10,
    vlan_cells: [4]VlanTagMode = .{ .untagged_pvid, .not_member, .not_member, .not_member },
};
```
