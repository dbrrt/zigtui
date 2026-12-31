# PortKnockStatus

`PortKnockStatus`: ephemeral Bastion / Single-Packet-Authorization (`fwknop`)
lease card tracking source IP, unlocked TCP/UDP port, TTL bar, and revoke key.

![PortKnockStatus](../screenshots/port_knock_status.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPortKnockStatus(s: *Stage) !void {
    try s.widget(zui.net.PortKnockStatus{
        .bastion_title = "SPA Bastion: fwknopd (nft)",
        .leases = &.{
            .{ .client_ip = "82.64.12.9", .unlocked_port = "tcp/22", .principal_tag = "chef-ed", .remaining_secs = 46, .window_secs = 60, .state = .open_window },
            .{ .client_ip = "176.158.9.4", .unlocked_port = "tcp/5432", .principal_tag = "cellar", .remaining_secs = 8, .window_secs = 60, .state = .closing_soon },
            .{ .client_ip = "91.160.4.2", .unlocked_port = "tcp/22", .principal_tag = "audit", .remaining_secs = 0, .window_secs = 60, .state = .revoked_closed },
        },
    });
}
```

## Reference

From [`src/widget/port_knock_status.zig`](../../src/widget/port_knock_status.zig).

```zig
pub const PortKnockStatus = struct {
    bastion_title: []const u8 = "SPA Bastion: fwknopd (nftables)",
    leases: []const PortKnockLeaseRow = &.{},
    selected: usize = 0,
    revoke_requested: ?usize = null,
    show_bars: bool = true,
    show_principals: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active SPA / port-knock leases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    open_success_style: Style = Style.default.withFg(.green).withBold(),
    closing_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    closed_danger_style: Style = Style.default.withFg(.red).withBold(),
    port_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn openLeaseCount(self: PortKnockStatus) usize;

    pub fn takeRevoke(self: *PortKnockStatus) ?usize;

    pub fn handleKey(self: *PortKnockStatus, key: Key) bool;

    pub fn handleMouse(self: *PortKnockStatus, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PortKnockStatus, area: Rect, buf: *Buffer) void;
};

pub const SpaLeaseState = enum {
    open_window,
    closing_soon,
    revoked_closed,
};

pub const PortKnockLeaseRow = struct {
    client_ip: []const u8,
    unlocked_port: []const u8 = "tcp/22",
    principal_tag: []const u8 = "chef-hmac",
    remaining_secs: u16 = 45,
    window_secs: u16 = 60,
    state: SpaLeaseState = .open_window,
};
```
