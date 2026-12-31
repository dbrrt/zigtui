# NodeAllocatable

`NodeAllocatable`: cluster node capacity bars comparing allocatable,
requested, actual used millicores, and cordoned/taint scheduling status.

![NodeAllocatable](../screenshots/node_allocatable.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNodeAllocatable(s: *Stage) !void {
    try s.widget(zui.ops.NodeAllocatable{
        .cluster_title = "Nodes: bistro-eu-1",
        .nodes = &.{
            .{ .node_name = "oven-n01", .allocatable_mcpu = 8000, .requested_mcpu = 6800, .used_mcpu = 4400, .schedule = .schedulable },
            .{ .node_name = "grill-n02", .allocatable_mcpu = 8000, .requested_mcpu = 7200, .used_mcpu = 5900, .schedule = .schedulable },
            .{ .node_name = "prep-n03", .allocatable_mcpu = 8000, .requested_mcpu = 5600, .used_mcpu = 2200, .taint_tag = "gpu", .schedule = .tainted },
            .{ .node_name = "cold-n04", .allocatable_mcpu = 8000, .requested_mcpu = 1600, .used_mcpu = 800, .schedule = .cordoned },
        },
    });
}
```

## Reference

From [`src/widget/node_allocatable.zig`](../../src/widget/node_allocatable.zig).

```zig
pub const NodeAllocatable = struct {
    cluster_title: []const u8 = "Cluster Node Capacity",
    nodes: []const NodeCapacityRow = &.{},
    selected: usize = 0,
    cordon_toggle_requested: ?usize = null,
    show_taints: bool = true,
    show_requested: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cluster nodes registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    used_success_style: Style = Style.default.withFg(.green).withBold(),
    req_info_style: Style = Style.default.withFg(.cyan),
    cordon_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drain_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn schedulableCount(self: NodeAllocatable) usize;

    pub fn clusterUsedPct(self: NodeAllocatable) u8;

    pub fn takeCordonToggle(self: *NodeAllocatable) ?usize;

    pub fn handleKey(self: *NodeAllocatable, key: Key) bool;

    pub fn handleMouse(self: *NodeAllocatable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NodeAllocatable, area: Rect, buf: *Buffer) void;
};

pub const ClusterNodeSchedule = enum {
    schedulable,
    cordoned,
    tainted,
    draining,
};

pub const NodeCapacityRow = struct {
    node_name: []const u8,
    allocatable_mcpu: u32 = 4000,
    requested_mcpu: u32 = 0,
    used_mcpu: u32 = 0,
    taint_tag: []const u8 = "",
    schedule: ClusterNodeSchedule = .schedulable,
};
```
