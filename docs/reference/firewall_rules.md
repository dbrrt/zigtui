# FirewallRules

`FirewallRules`: inbound and outbound packet rules with action, port, CIDR,
hit counts, and Space to turn a rule on or off.

![FirewallRules](../screenshots/firewall_rules.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFirewallRules(s: *Stage) !void {
    const enabled = try s.once([_]bool{ true, true, true, false });
    try s.widget(zui.net.FirewallRules{
        .enabled = enabled,
        .selected = 1,
        .rules = &.{
            .{ .action = .allow, .proto_port = "tcp/443", .source = "0.0.0.0/0", .note = "public menu", .hits = 48_200 },
            .{ .action = .limit, .proto_port = "tcp/22", .source = "10.0.0.0/24", .note = "kitchen ssh", .hits = 142 },
            .{ .action = .allow, .proto_port = "tcp/9100", .source = "10.0.2.0/24", .note = "printers", .hits = 9_410 },
            .{ .action = .deny, .direction = .out, .proto_port = "tcp/25", .source = "0.0.0.0/0", .note = "smtp" },
        },
    });
}
```

## Reference

From [`src/widget/firewall_rules.zig`](../../src/widget/firewall_rules.zig).

```zig
pub const FirewallRules = struct {
    rules: []const FirewallRule = &.{},
    /// Which rules are active; all of them when empty.
    enabled: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    allow_style: Style = Style.default.withFg(.green),
    deny_style: Style = Style.default.withFg(.red),
    limit_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, delete: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *FirewallRules) ?Request;

    /// Space enables or disables a rule, `n` adds one, Enter edits it, and `x`
    /// or Delete removes it.
    pub fn handleKey(self: *FirewallRules, key: Key, area: Rect) bool;

    /// Clicking the leading mark toggles a rule, a double click edits it, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *FirewallRules, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FirewallRules, area: Rect, buf: *Buffer) void;
};

pub const FirewallRule = struct {
    action: enum { allow, deny, limit } = .allow,
    direction: enum { in, out } = .in,
    proto_port: []const u8,
    source: []const u8 = "0.0.0.0/0",
    note: []const u8 = "",
    hits: u64 = 0,
};
```
