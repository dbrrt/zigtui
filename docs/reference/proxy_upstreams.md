# ProxyUpstreams

`ProxyUpstreams`: load-balancer backend targets with health state, routing
weight, active in-flight requests, p95 latency, and `d` to drain.

![ProxyUpstreams](../screenshots/proxy_upstreams.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProxyUpstreams(s: *Stage) !void {
    try s.widget(zui.net.ProxyUpstreams{
        .selected = 0,
        .upstreams = &.{
            .{ .address = "10.0.1.10:8080", .state = .healthy, .weight = 2, .active_reqs = 48, .p95_ms = 14 },
            .{ .address = "10.0.1.11:8080", .state = .degraded, .weight = 2, .active_reqs = 31, .p95_ms = 240 },
            .{ .address = "10.0.1.12:8080", .state = .draining, .weight = 1, .active_reqs = 4, .p95_ms = 19 },
            .{ .address = "10.0.1.13:8080", .state = .down, .weight = 1 },
        },
    });
}
```

## Reference

From [`src/widget/proxy_upstreams.zig`](../../src/widget/proxy_upstreams.zig).

```zig
pub const ProxyUpstreams = struct {
    upstreams: []const UpstreamTarget = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No upstreams",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, toggle_drain: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ProxyUpstreams) ?Request;

    /// Number of targets currently healthy.
    pub fn healthyCount(self: ProxyUpstreams) usize;

    /// Enter inspects a target, and `d` or Space drains or undrains it.
    pub fn handleKey(self: *ProxyUpstreams, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ProxyUpstreams, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProxyUpstreams, area: Rect, buf: *Buffer) void;
};

pub const UpstreamTarget = struct {
    address: []const u8,
    state: enum { healthy, degraded, draining, down } = .healthy,
    weight: u16 = 1,
    active_reqs: u32 = 0,
    p95_ms: u64 = 0,
};
```
