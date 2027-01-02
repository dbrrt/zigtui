# PacketDetailTree

`PacketDetailTree`: collapsible Wireshark PDML protocol dissection tree
mapping protocol layers and fields to byte spans in a `HexView`.

![PacketDetailTree](../screenshots/packet_detail_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPacketDetailTree(s: *Stage) !void {
    const folded = try s.once([_]bool{false} ** 5);
    try s.widget(zui.net.PacketDetailTree{
        .frame_title = "Frame #4 (218 bytes on wire)",
        .folded = folded,
        .selected = 3,
        .nodes = &.{
            .{ .label = "Ethernet II, Src: 00:16:3e:44:10:0c", .field_name = "eth", .depth = 0, .byte_start = 0, .byte_len = 14 },
            .{ .label = "Internet Protocol Version 4, Src: 10.0.4.12", .field_name = "ip", .depth = 0, .byte_start = 14, .byte_len = 20 },
            .{ .label = "Transmission Control Protocol, Src Port: 54322, Dst Port: 443", .field_name = "tcp", .depth = 0, .byte_start = 34, .byte_len = 32 },
            .{ .label = "Destination Port: 443", .field_name = "tcp.dstport", .depth = 1, .byte_start = 36, .byte_len = 2 },
            .{ .label = "Window update: 64240", .field_name = "tcp.window_size", .depth = 1, .byte_start = 48, .byte_len = 2, .severity = .note },
        },
    });
}
```

## Reference

From [`src/widget/packet_detail_tree.zig`](../../src/widget/packet_detail_tree.zig).

```zig
pub const PacketDetailTree = struct {
    frame_title: []const u8 = "Frame #1 Dissection",
    nodes: []const PacketFieldNode = &.{},
    /// Optional caller-owned fold flags indexed by node index (`true` = collapsed).
    folded: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    show_field_names: bool = true,
    show_byte_range: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Select a packet to inspect protocol layers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    proto_title_style: Style = Style.default.withFg(.cyan).withBold(),
    field_key_style: Style = Style.default.withFg(.magenta),
    note_info_style: Style = Style.default.withFg(.cyan),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityTag(sev: PacketFieldSeverity) []const u8;

    /// Node index activated with Enter or double-click on a leaf, once.
    pub fn takePicked(self: *PacketDetailTree) ?usize;

    pub fn hasChildren(self: PacketDetailTree, idx: usize) bool;

    pub fn isNodeFolded(self: PacketDetailTree, idx: usize) bool;

    /// Number of currently visible nodes after accounting for collapsed branches.
    pub fn visibleCount(self: PacketDetailTree) usize;

    /// Maps a visible row index (`0..visibleCount()`) to its index in `self.nodes`.
    pub fn nthVisible(self: PacketDetailTree, target_vis: usize) ?usize;

    /// Index into `self.nodes` of the currently selected visible row.
    pub fn selectedNodeIndex(self: PacketDetailTree) ?usize;

    /// Byte interval `[byte_start..byte_start + byte_len)` of the selected node, if non-empty.
    pub fn selectedByteRange(self: PacketDetailTree) ?HexRange;

    /// Byte interval of the enclosing top-level protocol (`depth == 0`) for layered `HexView` spans.
    pub fn parentProtocolByteRange(self: PacketDetailTree) ?HexRange;

    /// Deepest field node whose byte span covers `byte_offset` (for `HexView` click sync).
    pub fn nodeForByte(self: PacketDetailTree, byte_offset: usize) ?usize;

    /// Unfolds any collapsed ancestors of `node_idx` and moves `selected` to it.
    pub fn selectNodeIndex(self: *PacketDetailTree, node_idx: usize, body_height: u16) void;

    pub fn expandAll(self: *PacketDetailTree) void;

    pub fn collapseAll(self: *PacketDetailTree) void;

    pub fn handleKey(self: *PacketDetailTree, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *PacketDetailTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PacketDetailTree, area: Rect, buf: *Buffer) void;
};

/// Expert-info severity attached to a dissected field.
pub const PacketFieldSeverity = enum {
    normal,
    chat,
    note,
    warn,
    err,
};

/// One protocol layer or dissected field from a PDML `<proto>` / `<field>` tree.
pub const PacketFieldNode = struct {
    /// Human-readable `showname` or `show` text.
    label: []const u8,
    /// Display-filter abbreviation (`name`, e.g. `"tcp.dstport"`).
    field_name: []const u8 = "",
    /// Optional raw value or summary string.
    value: []const u8 = "",
    /// Nesting level (`0` for top-level protocol layers).
    depth: u8 = 0,
    /// Starting byte offset in the raw frame (`pos`).
    byte_start: usize = 0,
    /// Field length in bytes (`size`).
    byte_len: usize = 0,
    severity: PacketFieldSeverity = .normal,
};
```
