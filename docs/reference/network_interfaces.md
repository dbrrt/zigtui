# NetworkInterfaces

`NetworkInterfaces`: network links with their state, IP address, live
receive and transmit rates, and error counts.

![NetworkInterfaces](../screenshots/network_interfaces.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNetworkInterfaces(s: *Stage) !void {
    try s.widget(zui.sys.NetworkInterfaces{
        .selected = 0,
        .interfaces = &.{
            .{ .name = "en0", .kind = .eth, .address = "10.0.0.14/24", .rx_bytes_per_s = 2_359_296, .tx_bytes_per_s = 419_840 },
            .{ .name = "wlan0", .kind = .wifi, .address = "10.0.2.8/24", .rx_bytes_per_s = 655_360, .tx_bytes_per_s = 131_072, .errors = 3 },
            .{ .name = "wg0", .kind = .vpn, .address = "100.64.0.4/32", .rx_bytes_per_s = 24_576, .tx_bytes_per_s = 8_192 },
            .{ .name = "en1", .kind = .eth, .state = .down },
        },
    });
}
```

## Reference

From [`src/widget/network_interfaces.zig`](../../src/widget/network_interfaces.zig).

```zig
pub const NetworkInterfaces = struct {
    interfaces: []const NetInterface = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    rx_style: Style = Style.default.withFg(.cyan),
    tx_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, toggle: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *NetworkInterfaces) ?Request;

    /// Enter inspects an interface, and Space brings it up or down.
    pub fn handleKey(self: *NetworkInterfaces, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *NetworkInterfaces, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NetworkInterfaces, area: Rect, buf: *Buffer) void;
};

pub const NetInterface = struct {
    name: []const u8,
    kind: enum { eth, wifi, vpn, loop } = .eth,
    state: enum { up, down, dormant } = .up,
    address: []const u8 = "",
    rx_bytes_per_s: u64 = 0,
    tx_bytes_per_s: u64 = 0,
    errors: u64 = 0,
};
```
