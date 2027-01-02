# ConversationTable

`ConversationTable`: Wireshark bidirectional endpoint matrix (`tshark -z conv,*`)
across `TCP`, `UDP`, `IP`, `IPv6`, and `ETH` tabs with directional packet/byte splits.

![ConversationTable](../screenshots/conversation_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConversationTable(s: *Stage) !void {
    try s.widget(zui.net.ConversationTable{
        .proto = .tcp,
        .entries = &.{
            .{ .addr_a = "10.0.4.12:54322", .addr_b = "10.0.0.10:443", .pkts_a_to_b = 42, .bytes_a_to_b = 18400, .pkts_b_to_a = 58, .bytes_b_to_a = 84200, .duration_ms = 1420 },
            .{ .addr_a = "10.0.4.19:51104", .addr_b = "10.0.0.22:5432", .pkts_a_to_b = 19, .bytes_a_to_b = 6200, .pkts_b_to_a = 24, .bytes_b_to_a = 19800, .duration_ms = 640 },
            .{ .addr_a = "10.0.4.31:49810", .addr_b = "10.0.0.15:6379", .pkts_a_to_b = 11, .bytes_a_to_b = 1480, .pkts_b_to_a = 11, .bytes_b_to_a = 2910, .duration_ms = 180 },
        },
    });
}
```

## Reference

From [`src/widget/conversation_table.zig`](../../src/widget/conversation_table.zig).

```zig
pub const ConversationTable = struct {
    proto: ConversationProto = .tcp,
    sort_by: ConversationSort = .total_bytes,
    entries: []const ConversationEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    filter_requested: ?usize = null,
    show_directional: bool = true,
    show_duration: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active conversations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    tx_accent_style: Style = Style.default.withFg(.green),
    rx_info_style: Style = Style.default.withFg(.cyan),
    heavy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoLabel(p: ConversationProto) []const u8;

    pub fn sortLabel(s: ConversationSort) []const u8;

    /// Index into `self.entries` chosen with Enter or double-click, once.
    pub fn takeFilterRequest(self: *ConversationTable) ?usize;

    /// Maps display row `rank` to its underlying index in `self.entries` according to `sort_by`.
    pub fn sortedEntryIndex(self: ConversationTable, rank: usize) usize;

    pub fn handleKey(self: *ConversationTable, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ConversationTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConversationTable, area: Rect, buf: *Buffer) void;
};

pub const ConversationProto = enum {
    tcp,
    udp,
    ip,
    ipv6,
    eth,
};

pub const ConversationSort = enum {
    total_bytes,
    total_packets,
    duration,
    a_to_b_bytes,
};

/// One bidirectional conversation flow between `addr_a` and `addr_b`.
pub const ConversationEntry = struct {
    addr_a: []const u8,
    addr_b: []const u8,
    pkts_a_to_b: u64 = 0,
    bytes_a_to_b: u64 = 0,
    pkts_b_to_a: u64 = 0,
    bytes_b_to_a: u64 = 0,
    rel_start_ms: u64 = 0,
    duration_ms: u64 = 0,

    pub fn totalPackets(self: ConversationEntry) u64;

    pub fn totalBytes(self: ConversationEntry) u64;
};
```
