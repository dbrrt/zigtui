# PacketList

`PacketList`: Wireshark-style PSML packet summary table with customizable
columns, per-packet coloring rules, bookmark badges, and live-capture follow.

![PacketList](../screenshots/packet_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPacketList(s: *Stage) !void {
    try s.widget(zui.net.PacketList{
        .title = "Capture: bistro-pos.pcapng",
        .selected = 1,
        .packets = &.{
            .{ .number = 1, .timestamp = "0.000000", .source = "10.0.4.12", .destination = "10.0.0.10", .protocol = "TCP", .length = 74, .info = "54322 -> 443 [SYN] Seq=0 Win=64240", .mark = 'a' },
            .{ .number = 2, .timestamp = "0.001180", .source = "10.0.0.10", .destination = "10.0.4.12", .protocol = "TCP", .length = 74, .info = "443 -> 54322 [SYN, ACK] Seq=0 Ack=1" },
            .{ .number = 3, .timestamp = "0.003420", .source = "10.0.4.12", .destination = "10.0.0.10", .protocol = "TLSv1.3", .length = 517, .info = "Client Hello (SNI=pos.bistro.paris)" },
            .{ .number = 4, .timestamp = "0.009140", .source = "10.0.4.12", .destination = "10.0.0.10", .protocol = "HTTP/2", .length = 218, .info = "HEADERS[1]: POST /v1/orders", .mark = '*' },
        },
    });
}
```

## Reference

From [`src/widget/packet_list.zig`](../../src/widget/packet_list.zig).

```zig
pub const PacketList = struct {
    title: []const u8 = "Packet Capture",
    packets: []const PacketListRow = &.{},
    columns: []const PacketColumn = &default_columns,
    /// Total packets in capture when `packets` is a windowed slice; `0` uses `packets.len`.
    total_packets: usize = 0,
    selected: usize = 0,
    offset: usize = 0,
    inspect_requested: ?usize = null,
    /// Keep cursor pinned to newest packet during live capture (`f` toggles).
    live_follow: bool = false,
    show_marks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No captured packets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    proto_info_style: Style = Style.default.withFg(.cyan).withBold(),
    mark_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    live_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the packet index activated with Enter or double-click, once.
    pub fn takeInspect(self: *PacketList) ?usize;

    /// Currently highlighted packet row, if any.
    pub fn selectedPacket(self: PacketList) ?PacketListRow;

    /// Number of marked packets in `self.packets`.
    pub fn markedCount(self: PacketList) usize;

    /// Moves selection to `index` and reveals it within a body of `body_height` rows.
    pub fn selectIndex(self: *PacketList, index: usize, body_height: u16) void;

    pub fn handleKey(self: *PacketList, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *PacketList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PacketList, area: Rect, buf: *Buffer) void;
};

/// Column definition for `PacketList`. The final column expands to fill remaining width.
pub const PacketColumn = struct {
    title: []const u8,
    width: u16 = 10,
    right_align: bool = false,
};

pub const default_columns = [_]PacketColumn{
    .{ .title = "No.", .width = 5, .right_align = true },
    .{ .title = "Time", .width = 9, .right_align = true },
    .{ .title = "Source", .width = 15 },
    .{ .title = "Destination", .width = 15 },
    .{ .title = "Proto", .width = 6 },
    .{ .title = "Len", .width = 5, .right_align = true },
    .{ .title = "Info", .width = 24 },
};

/// One decoded PSML packet summary row.
pub const PacketListRow = struct {
    number: u32 = 1,
    timestamp: []const u8 = "0.000000",
    source: []const u8 = "",
    destination: []const u8 = "",
    protocol: []const u8 = "",
    length: u32 = 0,
    info: []const u8 = "",
    /// Optional custom PSML `<section>` values matching `PacketList.columns`.
    cells: []const []const u8 = &.{},
    /// Optional Wireshark coloring-rule foreground override (`.default` keeps default).
    fg: Color = .default,
    /// Optional Wireshark coloring-rule background override (`.default` keeps default).
    bg: Color = .default,
    /// Bookmark glyph (`0` for unmarked, `'*'` or `'a'..'z'`/`'A'..'Z'`).
    mark: u8 = 0,
};
```
