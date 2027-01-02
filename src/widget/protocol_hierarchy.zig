//! `ProtocolHierarchy`: Wireshark `io,phs` hierarchical protocol statistics
//! tree showing packet counts, byte volume, and percentage share bars.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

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
    pub fn takeFilterRequest(self: *ProtocolHierarchy) ?usize {
        return rows.take(&self.filter_requested);
    }

    pub fn effectiveTotalPackets(self: ProtocolHierarchy) u64 {
        var max_pkts: u64 = self.total_packets;
        for (self.nodes) |nd| {
            if (nd.packets > max_pkts) max_pkts = nd.packets;
        }
        return max_pkts;
    }

    pub fn effectiveTotalBytes(self: ProtocolHierarchy) u64 {
        var max_bytes: u64 = self.total_bytes;
        for (self.nodes) |nd| {
            if (nd.bytes > max_bytes) max_bytes = nd.bytes;
        }
        return max_bytes;
    }

    /// Integer percentage (`0..100`) of capture packets carried by `node_idx`.
    pub fn packetSharePercent(self: ProtocolHierarchy, node_idx: usize) u8 {
        if (node_idx >= self.nodes.len) return 0;
        const denom = self.effectiveTotalPackets();
        if (denom == 0) return 0;
        const num: u128 = @as(u128, self.nodes[node_idx].packets) * 100;
        return @intCast(@min(num / @as(u128, denom), 100));
    }

    fn bodyArea(self: ProtocolHierarchy, area: Rect) Rect {
        const has_hdr = self.show_header and area.height > 1;
        return if (has_hdr) .init(area.x, area.y + 1, area.width, area.height - 1) else area;
    }

    pub fn handleKey(self: *ProtocolHierarchy, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        if (key.matches('v', .{})) {
            self.show_bytes = !self.show_bytes;
            return true;
        }
        const n = self.nodes.len;
        if (n == 0) return false;
        if (key.is(.enter)) {
            self.filter_requested = @min(self.selected, n - 1);
            return true;
        }
        return rows.handleKey(self, key, n, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *ProtocolHierarchy, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
        if (n == 0 or area.isEmpty()) return false;
        return rows.pickMouse(self, event, "filter_requested", self.bodyArea(area), n);
    }

    fn fmtBytes(val: u64, out: *[20]u8) []const u8 {
        if (val >= 1024 * 1024) {
            return std.fmt.bufPrint(out, "{d}.{d}M", .{ val / (1024 * 1024), (val % (1024 * 1024)) * 10 / (1024 * 1024) }) catch "";
        }
        if (val >= 1024) {
            return std.fmt.bufPrint(out, "{d}.{d}K", .{ val / 1024, (val % 1024) * 10 / 1024 }) catch "";
        }
        return std.fmt.bufPrint(out, "{d}B", .{val}) catch "";
    }

    pub fn render(self: ProtocolHierarchy, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        const prt_st = self.proto_accent_style.over(self.style);
        const bar_st = self.bar_style.over(self.style);
        const unf_st = self.unfilled_style.over(self.style);
        const dom_st = self.dominant_warning_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const tot_pkts = self.effectiveTotalPackets();
        const tot_bytes = self.effectiveTotalBytes();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_bytes) {
                var tbbuf: [20]u8 = undefined;
                hdr = rows.rightFmt(hdr, 6, "{d} pkts | {s}", .{ tot_pkts, fmtBytes(tot_bytes, &tbbuf) }, meta, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} pkts", .{tot_pkts}, meta, buf);
            }
            rows.cut(hdr, self.title, hdr_st, buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        const sel = @min(self.selected, n - 1);
        const top = rows.viewport(self, n, body.height).reveal(sel);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const nd = self.nodes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;
            const row_rect: Rect = .init(body.x, y, body.width, 1);
            const sel_st = self.selected_style.over(self.style);
            if (is_sel) buf.fill(row_rect, " ", sel_st);

            var rem = row_rect;
            rem = rows.left(rem, if (is_sel) "▸ " else "  ", if (is_sel) sel_st else self.style, buf);

            const pct = self.packetSharePercent(idx);
            if (self.show_bars and rem.width >= 20) {
                const bar_w: u16 = 6;
                const filled: u16 = @intCast((@as(u32, pct) * bar_w + 50) / 100);
                var pct_buf: [8]u8 = undefined;
                const pct_txt = std.fmt.bufPrint(&pct_buf, "{d:>3}%", .{pct}) catch "";
                rem = rows.right(rem, pct_txt, 8, if (is_sel) sel_st else if (pct >= 70) dom_st else meta, buf);
                if (rem.width > bar_w + 8) {
                    const bx = rem.right() - bar_w;
                    var bi: u16 = 0;
                    while (bi < bar_w) : (bi += 1) {
                        const is_fill = bi < filled;
                        _ = buf.setCell(
                            bx + bi,
                            y,
                            if (is_fill) "█" else "░",
                            if (is_sel) sel_st else if (is_fill) bar_st else unf_st,
                        );
                    }
                    rem = .init(rem.x, y, rem.width - bar_w - 1, 1);
                }
            } else {
                rem = rows.rightFmt(rem, 6, "{d}%", .{pct}, if (is_sel) sel_st else meta, buf);
            }

            if (self.show_bytes) {
                var bbuf: [20]u8 = undefined;
                rem = rows.right(rem, fmtBytes(nd.bytes, &bbuf), 8, if (is_sel) sel_st else meta, buf);
            }
            rem = rows.rightFmt(rem, 8, "{d}p", .{nd.packets}, if (is_sel) sel_st else hdr_st, buf);

            const max_indent: u16 = if (rem.width > 6) @min(@as(u16, nd.depth) * 2, rem.width - 6) else 0;
            if (max_indent > 0) {
                rem = .init(rem.x + max_indent, y, rem.width - max_indent, 1);
            }
            if (nd.depth > 0) {
                rem = rows.left(rem, "└─ ", if (is_sel) sel_st else meta, buf);
            }

            var pbuf: [24]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{s} ", .{nd.protocol}) catch nd.protocol;
            rem = rows.left(rem, ptxt, if (is_sel) sel_st else prt_st, buf);

            if (nd.label.len > 0) {
                rows.cut(rem, nd.label, if (is_sel) sel_st else self.label_style.over(self.style), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "protocol hierarchy computes share percentages and emits filter request" {
    var ph: ProtocolHierarchy = .{
        .total_packets = 200,
        .total_bytes = 148 * 1024,
        .nodes = &.{
            .{ .protocol = "eth", .label = "Ethernet", .depth = 0, .packets = 200, .bytes = 148 * 1024 },
            .{ .protocol = "ip", .label = "IPv4", .depth = 1, .packets = 190, .bytes = 144 * 1024 },
            .{ .protocol = "tcp", .label = "Transmission Control", .depth = 2, .packets = 150, .bytes = 128 * 1024 },
            .{ .protocol = "tls", .label = "Transport Layer Security", .depth = 3, .packets = 110, .bytes = 104 * 1024 },
        },
    };
    const area: Rect = .init(0, 0, 72, 6);
    try testing.expectEqual(@as(u8, 75), ph.packetSharePercent(2));
    try testing.expect(ph.handleKey(.{ .code = .down }, area));
    try testing.expect(ph.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 2), ph.selected);
    try testing.expect(ph.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 2), ph.takeFilterRequest());

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    ph.render(area, &buf);
    try expectRender(testing.allocator, 0, 0, ph, "");
    try expectRender(testing.allocator, 1, 1, ProtocolHierarchy{}, "N");
}
