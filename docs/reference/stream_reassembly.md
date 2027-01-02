# StreamReassembly

`StreamReassembly`: Wireshark `Follow TCP/UDP Stream` conversational payload
viewer with client/server directional turns, ASCII/Hex/Raw views, and packet jump.

![StreamReassembly](../screenshots/stream_reassembly.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStreamReassembly(s: *Stage) !void {
    try s.widget(zui.net.StreamReassembly{
        .stream_title = "Follow TCP Stream #0",
        .client_endpoint = "10.0.4.12:54322",
        .server_endpoint = "10.0.0.10:8080",
        .turns = &.{
            .{ .packet_number = 4, .direction = .client_to_server, .payload = "POST /v1/orders HTTP/1.1\r\nHost: pos.bistro.paris\r\n" },
            .{ .packet_number = 6, .direction = .server_to_client, .payload = "HTTP/1.1 201 Created\r\nLocation: /v1/orders/1084\r\n" },
            .{ .packet_number = 9, .direction = .client_to_server, .payload = "{\"table\":7,\"dish\":\"Shoyu Ramen\"}" },
        },
    });
}
```

## Reference

From [`src/widget/stream_reassembly.zig`](../../src/widget/stream_reassembly.zig).

```zig
pub const StreamReassembly = struct {
    stream_title: []const u8 = "Follow TCP Stream #0",
    client_endpoint: []const u8 = "10.0.4.12:54322",
    server_endpoint: []const u8 = "10.0.0.10:8080",
    turns: []const StreamTurn = &.{},
    view_mode: StreamViewMode = .ascii,
    filter_dir: StreamFilterDir = .both,
    selected: usize = 0,
    offset: usize = 0,
    jump_packet: ?u32 = null,
    show_turn_headers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No reassembled stream payload",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    client_danger_style: Style = Style.default.withFg(.red),
    server_info_style: Style = Style.default.withFg(.cyan),
    turn_badge_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeTag(m: StreamViewMode) []const u8;

    pub fn filterTag(f: StreamFilterDir) []const u8;

    /// Packet number chosen with Enter to jump the main packet list, once.
    pub fn takeJumpPacket(self: *StreamReassembly) ?u32;

    pub fn filteredTurnCount(self: StreamReassembly) usize;

    pub fn nthFilteredTurn(self: StreamReassembly, target: usize) ?StreamTurn;

    /// Total payload bytes across turns matching `filter_dir`.
    pub fn totalVisibleBytes(self: StreamReassembly) usize;

    pub fn handleKey(self: *StreamReassembly, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *StreamReassembly, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StreamReassembly, area: Rect, buf: *Buffer) void;
};

pub const StreamDirection = enum {
    client_to_server,
    server_to_client,
};

pub const StreamViewMode = enum {
    ascii,
    hex_dump,
    raw,
};

pub const StreamFilterDir = enum {
    both,
    client_only,
    server_only,
};

/// One directional payload chunk in a reassembled TCP or UDP stream.
pub const StreamTurn = struct {
    packet_number: u32 = 1,
    direction: StreamDirection = .client_to_server,
    timestamp: []const u8 = "",
    payload: []const u8,
};
```
