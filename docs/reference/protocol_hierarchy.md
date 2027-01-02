# ProtocolHierarchy

`ProtocolHierarchy`: Wireshark `io,phs` hierarchical protocol statistics
tree showing packet counts, byte volume, and percentage share bars.

![ProtocolHierarchy](../screenshots/protocol_hierarchy.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProtocolHierarchy(s: *Stage) !void {
    try s.widget(zui.net.ProtocolHierarchy{
        .total_packets = 240,
        .total_bytes = 164 * 1024,
        .nodes = &.{
            .{ .protocol = "eth", .label = "Ethernet", .depth = 0, .packets = 240, .bytes = 164 * 1024 },
            .{ .protocol = "ip", .label = "IPv4", .depth = 1, .packets = 228, .bytes = 158 * 1024 },
            .{ .protocol = "tcp", .label = "TCP", .depth = 2, .packets = 196, .bytes = 146 * 1024 },
            .{ .protocol = "tls", .label = "TLSv1.3", .depth = 3, .packets = 144, .bytes = 118 * 1024 },
        },
    });
}
```

## Reference

From [`src/widget/protocol_hierarchy.zig`](../../src/widget/protocol_hierarchy.zig).

```zig
pub const ProtocolHierarchy = struct {
    title: []const u8 = "Protocol Hierarchy (io,phs)",
    /// Capture packet denominator; `0` derives from the largest node packet count.
    total_packets: u64 = 0,
    total_bytes: u64 = 0,
    nodes: []const ProtocolStatNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    filter_requested: ?usize = null,
    show_bars: bool = true,
    show_bytes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No protocol statistics",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    proto_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    bar_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withDim(),
    dominant_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Node index chosen with Enter or double-click to filter by protocol, once.
    pub fn takeFilterRequest(self: *ProtocolHierarchy) ?usize;

    pub fn effectiveTotalPackets(self: ProtocolHierarchy) u64;

    pub fn effectiveTotalBytes(self: ProtocolHierarchy) u64;

    /// Integer percentage (`0..100`) of capture packets carried by `node_idx`.
    pub fn packetSharePercent(self: ProtocolHierarchy, node_idx: usize) u8;

    pub fn handleKey(self: *ProtocolHierarchy, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ProtocolHierarchy, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProtocolHierarchy, area: Rect, buf: *Buffer) void;
};

/// One node in a `tshark -z io,phs` protocol hierarchy breakdown.
pub const ProtocolStatNode = struct {
    /// Display-filter protocol token (e.g. `"eth"`, `"ip"`, `"tcp"`, `"tls"`).
    protocol: []const u8,
    /// Optional descriptive name.
    label: []const u8 = "",
    depth: u8 = 0,
    packets: u64 = 0,
    bytes: u64 = 0,
};
```
