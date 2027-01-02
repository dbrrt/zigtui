//! `PacketDetailTree`: collapsible Wireshark PDML protocol dissection tree
//! mapping protocol layers and fields to byte spans in a `HexView`.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const hex_mod = @import("hex_view.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const HexRange = hex_mod.HexRange;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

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

    pub fn severityTag(sev: PacketFieldSeverity) []const u8 {
        return switch (sev) {
            .normal => "",
            .chat => "[CHAT]",
            .note => "[NOTE]",
            .warn => "[WARN]",
            .err => "[ERR!]",
        };
    }

    /// Node index activated with Enter or double-click on a leaf, once.
    pub fn takePicked(self: *PacketDetailTree) ?usize {
        return rows.take(&self.picked);
    }

    pub fn hasChildren(self: PacketDetailTree, idx: usize) bool {
        return idx + 1 < self.nodes.len and self.nodes[idx + 1].depth > self.nodes[idx].depth;
    }

    pub fn isNodeFolded(self: PacketDetailTree, idx: usize) bool {
        return idx < self.folded.len and self.folded[idx];
    }

    /// Number of currently visible nodes after accounting for collapsed branches.
    pub fn visibleCount(self: PacketDetailTree) usize {
        var count: usize = 0;
        var skip_above: ?u8 = null;
        for (self.nodes, 0..) |node, i| {
            if (skip_above) |d| {
                if (node.depth > d) continue;
                skip_above = null;
            }
            count += 1;
            if (self.isNodeFolded(i) and self.hasChildren(i)) {
                skip_above = node.depth;
            }
        }
        return count;
    }

    /// Maps a visible row index (`0..visibleCount()`) to its index in `self.nodes`.
    pub fn nthVisible(self: PacketDetailTree, target_vis: usize) ?usize {
        var count: usize = 0;
        var skip_above: ?u8 = null;
        for (self.nodes, 0..) |node, i| {
            if (skip_above) |d| {
                if (node.depth > d) continue;
                skip_above = null;
            }
            if (count == target_vis) return i;
            count += 1;
            if (self.isNodeFolded(i) and self.hasChildren(i)) {
                skip_above = node.depth;
            }
        }
        return null;
    }

    /// Index into `self.nodes` of the currently selected visible row.
    pub fn selectedNodeIndex(self: PacketDetailTree) ?usize {
        const vis_len = self.visibleCount();
        if (vis_len == 0) return null;
        return self.nthVisible(@min(self.selected, vis_len - 1));
    }

    /// Byte interval `[byte_start..byte_start + byte_len)` of the selected node, if non-empty.
    pub fn selectedByteRange(self: PacketDetailTree) ?HexRange {
        const idx = self.selectedNodeIndex() orelse return null;
        const nd = self.nodes[idx];
        if (nd.byte_len == 0) return null;
        return .{ .start = nd.byte_start, .end = nd.byte_start +| nd.byte_len };
    }

    /// Byte interval of the enclosing top-level protocol (`depth == 0`) for layered `HexView` spans.
    pub fn parentProtocolByteRange(self: PacketDetailTree) ?HexRange {
        var idx = self.selectedNodeIndex() orelse return null;
        while (idx > 0 and self.nodes[idx].depth > 0) : (idx -= 1) {}
        const nd = self.nodes[idx];
        if (nd.byte_len == 0) return null;
        return .{ .start = nd.byte_start, .end = nd.byte_start +| nd.byte_len };
    }

    /// Deepest field node whose byte span covers `byte_offset` (for `HexView` click sync).
    pub fn nodeForByte(self: PacketDetailTree, byte_offset: usize) ?usize {
        var best: ?usize = null;
        var best_depth: u8 = 0;
        var best_len: usize = std.math.maxInt(usize);
        for (self.nodes, 0..) |nd, i| {
            if (nd.byte_len == 0) continue;
            const end = nd.byte_start +| nd.byte_len;
            if (byte_offset < nd.byte_start or byte_offset >= end) continue;
            if (best == null or nd.depth > best_depth or (nd.depth == best_depth and nd.byte_len <= best_len)) {
                best = i;
                best_depth = nd.depth;
                best_len = nd.byte_len;
            }
        }
        return best;
    }

    /// Unfolds any collapsed ancestors of `node_idx` and moves `selected` to it.
    pub fn selectNodeIndex(self: *PacketDetailTree, node_idx: usize, body_height: u16) void {
        if (node_idx >= self.nodes.len) return;
        // Unfold ancestors if `folded` is mutable and covers them.
        var need_depth = self.nodes[node_idx].depth;
        var i = node_idx;
        while (i > 0 and need_depth > 0) {
            i -= 1;
            if (self.nodes[i].depth < need_depth) {
                if (i < self.folded.len) self.folded[i] = false;
                need_depth = self.nodes[i].depth;
            }
        }
        // Locate visible index.
        var vis_idx: usize = 0;
        var skip_above: ?u8 = null;
        for (self.nodes, 0..) |nd, idx| {
            if (skip_above) |d| {
                if (nd.depth > d) continue;
                skip_above = null;
            }
            if (idx == node_idx) {
                self.selected = vis_idx;
                const total_vis = self.visibleCount();
                self.offset = rows.viewport(self, total_vis, body_height).reveal(vis_idx);
                return;
            }
            vis_idx += 1;
            if (self.isNodeFolded(idx) and self.hasChildren(idx)) {
                skip_above = nd.depth;
            }
        }
    }

    pub fn expandAll(self: *PacketDetailTree) void {
        for (self.folded) |*f| f.* = false;
    }

    pub fn collapseAll(self: *PacketDetailTree) void {
        for (self.folded, 0..) |*f, i| {
            if (i < self.nodes.len and self.hasChildren(i)) f.* = true;
        }
        const vis_len = self.visibleCount();
        if (vis_len > 0) self.selected = @min(self.selected, vis_len - 1);
    }

    fn bodyArea(self: PacketDetailTree, area: Rect) Rect {
        const has_hdr = self.show_header and area.height > 1;
        return if (has_hdr) .init(area.x, area.y + 1, area.width, area.height - 1) else area;
    }

    fn setFold(self: *PacketDetailTree, node_idx: usize, to: ?bool) bool {
        if (node_idx >= self.folded.len or !self.hasChildren(node_idx)) return false;
        const next = to orelse !self.folded[node_idx];
        if (self.folded[node_idx] == next) return false;
        self.folded[node_idx] = next;
        const vis_len = self.visibleCount();
        if (vis_len > 0) self.selected = @min(self.selected, vis_len - 1);
        return true;
    }

    pub fn handleKey(self: *PacketDetailTree, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.show_field_names = !self.show_field_names;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_byte_range = !self.show_byte_range;
            return true;
        }
        const vis_len = self.visibleCount();
        if (vis_len == 0) return false;
        const cur = @min(self.selected, vis_len - 1);
        const node_idx = self.nthVisible(cur) orelse return false;
        const body_h = self.bodyArea(area).height;

        if (key.is(.enter)) {
            self.picked = node_idx;
            return true;
        }
        if (key.matches(' ', .{})) {
            return self.setFold(node_idx, null);
        }
        if (key.is(.left) or key.matches('h', .{})) {
            if (self.setFold(node_idx, true)) return true;
            // Jump to parent node if already folded or a leaf.
            const cur_depth = self.nodes[node_idx].depth;
            if (cur_depth > 0) {
                var p = node_idx;
                while (p > 0) {
                    p -= 1;
                    if (self.nodes[p].depth < cur_depth) {
                        self.selectNodeIndex(p, body_h);
                        return true;
                    }
                }
            }
            return false;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            return self.setFold(node_idx, false);
        }
        return rows.handleKey(self, key, vis_len, body_h);
    }

    pub fn handleMouse(self: *PacketDetailTree, event: MouseEvent, area: Rect) bool {
        const vis_len = self.visibleCount();
        if (vis_len == 0 or area.isEmpty()) return false;
        const body = self.bodyArea(area);
        const hit = rows.handleMouse(self, event, body, vis_len);
        if (hit == .row) {
            if (self.nthVisible(hit.row)) |node_idx| {
                const indent: u16 = @min(@as(u16, self.nodes[node_idx].depth) * 2, body.width);
                const on_twisty = event.col <= body.x +| indent +| 1;
                if (event.clicks == 2 or on_twisty) {
                    if (!self.setFold(node_idx, null) and event.clicks == 2) {
                        self.picked = node_idx;
                    }
                }
            }
        }
        return hit != .none;
    }

    pub fn render(self: PacketDetailTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        const proto_st = self.proto_title_style.over(self.style);
        const key_st = self.field_key_style.over(self.style);
        const note_st = self.note_info_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);

        const vis_len = self.visibleCount();
        if (vis_len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, vis_len - 1);
        const sel_node_idx = self.nthVisible(sel) orelse 0;
        const sel_node = self.nodes[sel_node_idx];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_byte_range and sel_node.byte_len > 0) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "bytes {d}..{d} ({d}B)",
                    .{ sel_node.byte_start, sel_node.byte_start +| (sel_node.byte_len - 1), sel_node.byte_len },
                    meta,
                    buf,
                );
            }
            if (self.show_field_names and sel_node.field_name.len > 0) {
                hdr = rows.right(hdr, sel_node.field_name, 6, key_st, buf);
            }
            rows.cut(hdr, self.frame_title, hdr_st, buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        const top = rows.viewport(self, vis_len, body.height).reveal(sel);

        var vis_i: usize = 0;
        var drawn: u16 = 0;
        var skip_above: ?u8 = null;
        for (self.nodes, 0..) |nd, node_idx| {
            if (drawn >= body.height) break;
            if (skip_above) |d| {
                if (nd.depth > d) continue;
                skip_above = null;
            }
            const folded_here = self.isNodeFolded(node_idx) and self.hasChildren(node_idx);
            defer {
                if (folded_here) skip_above = nd.depth;
                vis_i += 1;
            }
            if (vis_i < top) continue;

            const is_sel = (vis_i == sel) and self.focused;
            const y = body.y + drawn;
            drawn += 1;

            const row_rect: Rect = .init(body.x, y, body.width, 1);
            if (is_sel) buf.fill(row_rect, " ", self.selected_style.over(self.style));

            var rem = row_rect;
            if (self.show_byte_range and nd.byte_len > 0) {
                rem = rows.rightFmt(
                    rem,
                    8,
                    "@{d}+{d}B",
                    .{ nd.byte_start, nd.byte_len },
                    if (is_sel) self.selected_style.over(self.style) else meta,
                    buf,
                );
            }
            if (self.show_field_names and nd.field_name.len > 0) {
                var kbuf: [48]u8 = undefined;
                const ktxt = std.fmt.bufPrint(&kbuf, "[{s}]", .{nd.field_name}) catch nd.field_name;
                rem = rows.right(
                    rem,
                    ktxt,
                    8,
                    if (is_sel) self.selected_style.over(self.style) else key_st,
                    buf,
                );
            }
            if (nd.severity != .normal) {
                const sev_st = switch (nd.severity) {
                    .normal => meta,
                    .chat, .note => note_st,
                    .warn => warn_st,
                    .err => err_st,
                };
                rem = rows.right(
                    rem,
                    severityTag(nd.severity),
                    6,
                    if (is_sel) self.selected_style.over(self.style) else sev_st,
                    buf,
                );
            }

            const max_indent: u16 = if (rem.width > 4) @min(@as(u16, nd.depth) * 2, rem.width - 4) else 0;
            if (max_indent > 0) {
                rem = .init(rem.x + max_indent, rem.y, rem.width - max_indent, 1);
            }
            const glyph = if (self.hasChildren(node_idx))
                (if (folded_here) "▸ " else "▾ ")
            else
                "• ";
            rem = rows.left(
                rem,
                glyph,
                if (is_sel) self.selected_style.over(self.style) else if (nd.depth == 0) proto_st else meta,
                buf,
            );

            const label_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (nd.depth == 0)
                proto_st
            else
                self.label_style.over(self.style);
            rows.cut(rem, nd.label, label_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "packet detail tree folds protocol layers and maps byte ranges bidirectionally" {
    var folded = [_]bool{ false, false, false, false, false };
    var tree: PacketDetailTree = .{
        .folded = &folded,
        .nodes = &.{
            .{ .label = "Ethernet II, Src: 00:16:3e:11:22:33", .field_name = "eth", .depth = 0, .byte_start = 0, .byte_len = 14 },
            .{ .label = "Destination: 00:16:3e:aa:bb:cc", .field_name = "eth.dst", .depth = 1, .byte_start = 0, .byte_len = 6 },
            .{ .label = "Transmission Control Protocol, Src Port: 54322, Dst Port: 443", .field_name = "tcp", .depth = 0, .byte_start = 34, .byte_len = 32 },
            .{ .label = "Source Port: 54322", .field_name = "tcp.srcport", .depth = 1, .byte_start = 34, .byte_len = 2 },
            .{ .label = "TCP Retransmission", .field_name = "tcp.analysis.retransmission", .depth = 1, .byte_start = 34, .byte_len = 32, .severity = .warn },
        },
        .selected = 3,
    };
    const area: Rect = .init(0, 0, 74, 6);
    try testing.expectEqual(@as(usize, 34), tree.selectedByteRange().?.start);
    try testing.expectEqual(@as(usize, 36), tree.selectedByteRange().?.end);
    try testing.expectEqual(@as(usize, 66), tree.parentProtocolByteRange().?.end);
    try testing.expectEqual(@as(?usize, 3), tree.nodeForByte(35));
    try testing.expectEqual(@as(?usize, 1), tree.nodeForByte(4));

    // Left arrow jumps from child `tcp.srcport` to parent `tcp`, then folds `tcp`.
    try testing.expect(tree.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(@as(?usize, 2), tree.selectedNodeIndex());
    try testing.expect(tree.handleKey(.{ .code = .left }, area));
    try testing.expect(folded[2]);
    try testing.expectEqual(@as(usize, 3), tree.visibleCount());

    // Selecting folded child unfolds `tcp` automatically.
    tree.selectNodeIndex(4, 5);
    try testing.expect(!folded[2]);
    try testing.expectEqual(@as(?usize, 4), tree.selectedNodeIndex());

    try testing.expect(tree.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 4), tree.takePicked());

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    tree.render(area, &buf);
    try expectRender(testing.allocator, 0, 0, tree, "");
    try expectRender(testing.allocator, 1, 1, PacketDetailTree{}, "S");
}
