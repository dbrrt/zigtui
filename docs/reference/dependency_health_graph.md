# DependencyHealthGraph

`DependencyHealthGraph`: service call topology colored by real-time error
rate, p99 latency, and degraded downstream edges.

![DependencyHealthGraph](../screenshots/dependency_health_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDependencyHealthGraph(s: *Stage) !void {
    try s.widget(zui.ops.DependencyHealthGraph{
        .topology_title = "Topology: bistro-mesh",
        .edges = &.{
            .{ .caller = "pos-edge", .callee = "order-api", .error_bp = 12, .p99_ms = 28 },
            .{ .caller = "order-api", .callee = "pg-recipes", .error_bp = 380, .p99_ms = 640 },
            .{ .caller = "order-api", .callee = "kds-broker", .error_bp = 40, .p99_ms = 310 },
            .{ .caller = "kds-broker", .callee = "oven-plc", .error_bp = 0, .p99_ms = 14 },
        },
    });
}
```

## Reference

From [`src/widget/dependency_health_graph.zig`](../../src/widget/dependency_health_graph.zig).

```zig
pub const DependencyHealthGraph = struct {
    topology_title: []const u8 = "Service Call Topology",
    warn_error_bp: u16 = 100,
    warn_p99_ms: u32 = 250,
    edges: []const ServiceCallEdge = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_p99_latency: bool = true,
    show_error_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No service dependency edges",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    broken_danger_style: Style = Style.default.withFg(.red).withBold(),
    edge_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn degradedEdgeCount(self: DependencyHealthGraph) usize;

    pub fn takeTrace(self: *DependencyHealthGraph) ?usize;

    pub fn handleKey(self: *DependencyHealthGraph, key: Key) bool;

    pub fn handleMouse(self: *DependencyHealthGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DependencyHealthGraph, area: Rect, buf: *Buffer) void;
};

pub const ServiceCallEdge = struct {
    caller: []const u8,
    callee: []const u8,
    error_bp: u16 = 0,
    p99_ms: u32 = 12,
};
```
