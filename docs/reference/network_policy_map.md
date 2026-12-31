# NetworkPolicyMap

`NetworkPolicyMap`: pod-selector ingress/egress allow matrix verifying
permitted port paths between workload tiers.

![NetworkPolicyMap](../screenshots/network_policy_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNetworkPolicyMap(s: *Stage) !void {
    try s.widget(zui.ops.NetworkPolicyMap{
        .namespace_title = "NetPol: kitchen-mesh",
        .rules = &.{
            .{ .source_tier = "pos-edge", .dest_tier = "order-api", .port_proto = "8443/tcp", .direction = "ING", .verdict = .allow },
            .{ .source_tier = "order-api", .dest_tier = "pg-recipes", .port_proto = "5432/tcp", .direction = "EGR", .verdict = .allow },
            .{ .source_tier = "pos-edge", .dest_tier = "pg-recipes", .port_proto = "5432/tcp", .direction = "EGR", .verdict = .deny },
            .{ .source_tier = "oven-iot", .dest_tier = "telemetry", .port_proto = "4317/tcp", .direction = "EGR", .verdict = .log_only },
        },
    });
}
```

## Reference

From [`src/widget/network_policy_map.zig`](../../src/widget/network_policy_map.zig).

```zig
pub const NetworkPolicyMap = struct {
    namespace_title: []const u8 = "NetworkPolicy Paths",
    rules: []const PolicyPathRule = &.{},
    selected: usize = 0,
    verify_requested: ?usize = null,
    show_ports: bool = true,
    show_directions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No NetworkPolicy paths",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    log_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    port_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: PolicyVerdictCell) []const u8;

    pub fn deniedCount(self: NetworkPolicyMap) usize;

    pub fn takeVerify(self: *NetworkPolicyMap) ?usize;

    pub fn handleKey(self: *NetworkPolicyMap, key: Key) bool;

    pub fn handleMouse(self: *NetworkPolicyMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NetworkPolicyMap, area: Rect, buf: *Buffer) void;
};

pub const PolicyVerdictCell = enum {
    allow,
    deny,
    log_only,
};

pub const PolicyPathRule = struct {
    source_tier: []const u8,
    dest_tier: []const u8,
    port_proto: []const u8 = "443/tcp",
    direction: []const u8 = "ING",
    verdict: PolicyVerdictCell = .allow,
};
```
