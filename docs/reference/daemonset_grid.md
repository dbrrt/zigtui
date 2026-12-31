# DaemonsetGrid

`DaemonsetGrid`: node-by-DaemonSet rollout matrix highlighting missing,
pending, outdated, and healthy system agents across cluster nodes.

![DaemonsetGrid](../screenshots/daemonset_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDaemonsetGrid(s: *Stage) !void {
    try s.widget(zui.ops.DaemonsetGrid{
        .cluster_title = "DaemonSets: bistro-eu-1",
        .agents = &.{
            .{ .agent_name = "log-shipper", .revision = "v14", .node_states = &.{ .healthy, .healthy, .healthy, .outdated, .healthy } },
            .{ .agent_name = "ebpf-sensor", .revision = "v9", .node_states = &.{ .healthy, .healthy, .pending, .healthy, .healthy } },
            .{ .agent_name = "csi-nvme", .revision = "v6", .node_states = &.{ .healthy, .missing, .healthy, .healthy, .healthy } },
            .{ .agent_name = "mesh-proxy", .revision = "v21", .node_states = &.{ .healthy, .healthy, .healthy, .healthy, .healthy } },
        },
    });
}
```

## Reference

From [`src/widget/daemonset_grid.zig`](../../src/widget/daemonset_grid.zig).

```zig
pub const DaemonsetGrid = struct {
    cluster_title: []const u8 = "DaemonSet Rollout Matrix",
    agents: []const DaemonsetAgentRow = &.{},
    selected: usize = 0,
    rollout_requested: ?usize = null,
    show_revisions: bool = true,
    show_summary_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DaemonSets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    outdated_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cellGlyph(s: AgentPodStatus) []const u8;

    pub fn unhealthyCellCount(self: DaemonsetGrid) usize;

    pub fn takeRollout(self: *DaemonsetGrid) ?usize;

    pub fn handleKey(self: *DaemonsetGrid, key: Key) bool;

    pub fn handleMouse(self: *DaemonsetGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DaemonsetGrid, area: Rect, buf: *Buffer) void;
};

pub const AgentPodStatus = enum {
    healthy,
    outdated,
    pending,
    missing,
};

pub const DaemonsetAgentRow = struct {
    agent_name: []const u8,
    revision: []const u8 = "v1",
    node_states: []const AgentPodStatus = &.{},
};
```
