# PortList

`PortList`: local listening TCP and UDP ports with bind address, owning
process, PID, optional tunnel target, and keys to inspect or terminate.

![PortList](../screenshots/port_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPortList(s: *Stage) !void {
    try s.widget(zui.net.PortList{
        .selected = 0,
        .ports = &.{
            .{ .port = 3000, .protocol = .tcp, .bind = "0.0.0.0", .exposed = true, .process = "menu-web", .pid = 4120, .forwarded = "443" },
            .{ .port = 5432, .protocol = .tcp, .bind = "127.0.0.1", .process = "postgres", .pid = 884 },
            .{ .port = 9100, .protocol = .tcp, .bind = "10.0.2.4", .exposed = true, .process = "ticket-print", .pid = 1902 },
            .{ .port = 8125, .protocol = .udp, .bind = "127.0.0.1", .process = "statsd", .pid = 612 },
        },
    });
}
```

## Reference

From [`src/widget/port_list.zig`](../../src/widget/port_list.zig).

```zig
pub const PortList = struct {
    ports: []const ListeningPort = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No listening ports",
    focused: bool = true,
    style: Style = .{},
    local_style: Style = Style.default.withFg(.green),
    exposed_style: Style = Style.default.withFg(.yellow),
    port_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, kill: usize, forward: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *PortList) ?Request;

    /// Enter inspects a listener, `k` asks to stop its process, and `f` asks
    /// to forward the port.
    pub fn handleKey(self: *PortList, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *PortList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PortList, area: Rect, buf: *Buffer) void;
};

pub const ListeningPort = struct {
    port: u16,
    protocol: enum { tcp, udp } = .tcp,
    bind: []const u8 = "127.0.0.1",
    exposed: bool = false,
    process: []const u8 = "",
    pid: u32 = 0,
    forwarded: []const u8 = "",
};
```
