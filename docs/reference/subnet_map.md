# SubnetMap

`SubnetMap`: visual CIDR address-space IPAM block map showing allocated
child subnets, free address gaps, and per-subnet utilization bars.

![SubnetMap](../screenshots/subnet_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSubnetMap(s: *Stage) !void {
    try s.widget(zui.net.SubnetMap{
        .supernet_title = "IPAM Supernet 10.44.0.0/16",
        .subnets = &.{
            .{ .cidr_block = "10.44.10.0/24", .purpose = "kitchen-kds", .status = .allocated, .used_pct = 91 },
            .{ .cidr_block = "10.44.20.0/24", .purpose = "dining-pos", .status = .allocated, .used_pct = 62 },
            .{ .cidr_block = "10.44.30.0/24", .purpose = "unallocated", .status = .free_gap, .used_pct = 0 },
        },
    });
}
```

## Reference

From [`src/widget/subnet_map.zig`](../../src/widget/subnet_map.zig).

```zig
pub const SubnetMap = struct {
    supernet_title: []const u8 = "IPAM Supernet 10.44.0.0/16",
    high_util_pct: u8 = 85,
    subnets: []const ChildSubnetRow = &.{},
    selected: usize = 0,
    carve_requested: ?usize = null,
    show_bars: bool = true,
    show_purpose: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No child CIDR blocks allocated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    free_success_style: Style = Style.default.withFg(.green),
    dense_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cidr_info_style: Style = Style.default.withFg(.cyan),
    reserved_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn freeBlockCount(self: SubnetMap) usize;

    pub fn takeCarve(self: *SubnetMap) ?usize;

    pub fn handleKey(self: *SubnetMap, key: Key) bool;

    pub fn handleMouse(self: *SubnetMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SubnetMap, area: Rect, buf: *Buffer) void;
};

pub const SubnetBlockStatus = enum {
    allocated,
    reserved_infra,
    free_gap,
};

pub const ChildSubnetRow = struct {
    cidr_block: []const u8,
    purpose: []const u8,
    status: SubnetBlockStatus = .allocated,
    used_pct: u8 = 0,
};
```
