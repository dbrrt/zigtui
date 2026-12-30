# ConnectionList

`ConnectionList`: open sockets, which program has them, and what goes
through them.

![ConnectionList](../screenshots/connection_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConnectionList(s: *Stage) !void {
    try s.widget(zui.net.ConnectionList{
        .selected = 2,
        .connections = &.{
            .{ .process = "kitchen", .local = "*:8080", .state = .listening },
            .{ .process = "kitchen", .local = ":8080", .remote = "10.0.0.21:51422", .sent = 48_000, .received = 1200 },
            .{ .process = "kitchen", .local = ":8080", .remote = "10.0.0.34:40118", .sent = 310, .received = 95 },
            .{ .process = "kitchen", .local = ":53344", .remote = "10.0.1.5:5432", .sent = 5200, .received = 81_000 },
            .{ .process = "receipts", .local = ":53390", .remote = "printer:9100", .state = .connecting },
            .{ .process = "resolver", .protocol = "udp", .local = ":53", .remote = "10.0.0.1:53", .state = .closing },
        },
    });
}
```

## Reference

From [`src/widget/connection_list.zig`](../../src/widget/connection_list.zig).

```zig
pub const ConnectionList = struct {
    connections: []const Connection = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The one to close.
    closing: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    open_style: Style = Style.default.withFg(.green),
    listening_style: Style = Style.default.withFg(.blue),
    changing_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeClosing(self: *ConnectionList) ?usize;

    /// `x` asks to close a connection.
    pub fn handleKey(self: *ConnectionList, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *ConnectionList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConnectionList, area: Rect, buf: *Buffer) void;
};

pub const Connection = struct {
    protocol: []const u8 = "tcp",
    local: []const u8,
    /// Empty while it listens.
    remote: []const u8 = "",
    state: enum { listening, connecting, open, closing } = .open,
    process: []const u8 = "",
    /// Bytes per second.
    sent: u64 = 0,
    received: u64 = 0,
};
```
