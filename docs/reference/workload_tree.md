# WorkloadTree

`WorkloadTree`: namespace -> deployment -> replicaset -> pod -> container
hierarchy with ready replica counts and restart badges.

![WorkloadTree](../screenshots/workload_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorkloadTree(s: *Stage) !void {
    try s.widget(zui.ops.WorkloadTree{
        .cluster_name = "Workloads: kitchen-prod",
        .items = &.{
            .{ .name = "bistro-orders", .kind = .namespace, .ready_count = 5, .desired_count = 6 },
            .{ .name = "ticket-router", .kind = .deployment, .ready_count = 3, .desired_count = 3, .restarts = 0 },
            .{ .name = "ticket-7d4b", .kind = .replicaset, .ready_count = 3, .desired_count = 3, .restarts = 0 },
            .{ .name = "ticket-7d4b-p1", .kind = .pod, .ready_count = 2, .desired_count = 2, .restarts = 1 },
            .{ .name = "oven-bridge", .kind = .container, .ready_count = 0, .desired_count = 1, .restarts = 4 },
        },
    });
}
```

## Reference

From [`src/widget/workload_tree.zig`](../../src/widget/workload_tree.zig).

```zig
pub const WorkloadTree = struct {
    cluster_name: []const u8 = "Workloads",
    items: []const WorkloadNodeRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_restarts: bool = true,
    show_kind_tags: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No workloads in cluster",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crash_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WorkloadKind) []const u8;

    pub fn kindDepth(k: WorkloadKind) u8;

    pub fn totalRestarts(self: WorkloadTree) u64;

    pub fn takeInspect(self: *WorkloadTree) ?usize;

    pub fn handleKey(self: *WorkloadTree, key: Key) bool;

    pub fn handleMouse(self: *WorkloadTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WorkloadTree, area: Rect, buf: *Buffer) void;
};

pub const WorkloadKind = enum {
    namespace,
    deployment,
    replicaset,
    pod,
    container,
};

pub const WorkloadNodeRow = struct {
    name: []const u8,
    kind: WorkloadKind = .pod,
    ready_count: u16 = 1,
    desired_count: u16 = 1,
    restarts: u16 = 0,
};
```
