# LoadBalancerPools

`LoadBalancerPools`: L4/L7 pool members table displaying balancing algorithm
(`ewma`/`least_conn`), active connections, traffic weight, and drain state.

![LoadBalancerPools](../screenshots/load_balancer_pools.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLoadBalancerPools(s: *Stage) !void {
    try s.widget(zui.net.LoadBalancerPools{
        .pool_title = "L7 Pool: kds-orders (ewma)",
        .members = &.{
            .{ .backend_endpoint = "10.44.4.11:8080", .algo_tag = "ewma", .active_conns = 84, .weight = 100, .state = .healthy_up },
            .{ .backend_endpoint = "10.44.4.12:8080", .algo_tag = "ewma", .active_conns = 79, .weight = 100, .state = .healthy_up },
            .{ .backend_endpoint = "10.44.4.13:8080", .algo_tag = "ewma", .active_conns = 11, .weight = 25, .state = .draining },
        },
    });
}
```

## Reference

From [`src/widget/load_balancer_pools.zig`](../../src/widget/load_balancer_pools.zig).

```zig
pub const LoadBalancerPools = struct {
    pool_title: []const u8 = "L7 Pool: api-orders (ewma)",
    members: []const LbPoolMemberRow = &.{},
    selected: usize = 0,
    drain_requested: ?usize = null,
    show_weights: bool = true,
    show_algo: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No load-balancer pool members",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    draining_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failing_danger_style: Style = Style.default.withFg(.red).withBold(),
    conn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: LbMemberState) []const u8;

    pub fn healthyMemberCount(self: LoadBalancerPools) usize;

    pub fn takeDrain(self: *LoadBalancerPools) ?usize;

    pub fn handleKey(self: *LoadBalancerPools, key: Key) bool;

    pub fn handleMouse(self: *LoadBalancerPools, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LoadBalancerPools, area: Rect, buf: *Buffer) void;
};

pub const LbMemberState = enum {
    healthy_up,
    draining,
    probe_failing,
};

pub const LbPoolMemberRow = struct {
    backend_endpoint: []const u8,
    algo_tag: []const u8 = "ewma",
    active_conns: u16 = 0,
    weight: u8 = 100,
    state: LbMemberState = .healthy_up,
};
```
