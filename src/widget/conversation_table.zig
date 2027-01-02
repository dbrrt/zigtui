//! `ConversationTable`: Wireshark bidirectional endpoint matrix (`tshark -z conv,*`)
//! across `TCP`, `UDP`, `IP`, `IPv6`, and `ETH` tabs with directional packet/byte splits.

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

    pub fn totalPackets(self: ConversationEntry) u64 {
        return self.pkts_a_to_b +| self.pkts_b_to_a;
    }

    pub fn totalBytes(self: ConversationEntry) u64 {
        return self.bytes_a_to_b +| self.bytes_b_to_a;
    }
};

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

    pub fn protoLabel(p: ConversationProto) []const u8 {
        return switch (p) {
            .tcp => "TCP",
            .udp => "UDP",
            .ip => "IP",
            .ipv6 => "IPv6",
            .eth => "ETH",
        };
    }

    pub fn sortLabel(s: ConversationSort) []const u8 {
        return switch (s) {
            .total_bytes => "sort:bytes▼",
            .total_packets => "sort:pkts▼",
            .duration => "sort:dur▼",
            .a_to_b_bytes => "sort:tx▼",
        };
    }

    /// Index into `self.entries` chosen with Enter or double-click, once.
    pub fn takeFilterRequest(self: *ConversationTable) ?usize {
        return rows.take(&self.filter_requested);
    }

    fn metricOf(entry: ConversationEntry, sort_by: ConversationSort) u64 {
        return switch (sort_by) {
            .total_bytes => entry.totalBytes(),
            .total_packets => entry.totalPackets(),
            .duration => entry.duration_ms,
            .a_to_b_bytes => entry.bytes_a_to_b,
        };
    }

    /// Maps display row `rank` to its underlying index in `self.entries` according to `sort_by`.
    pub fn sortedEntryIndex(self: ConversationTable, rank: usize) usize {
        const n = self.entries.len;
        if (n == 0) return 0;
        const clamped = @min(rank, n - 1);
        if (n > 128) return clamped;
        var order: [128]usize = undefined;
        for (0..n) |i| order[i] = i;
        // Stable insertion sort descending by chosen metric.
        var i: usize = 1;
        while (i < n) : (i += 1) {
            const key_idx = order[i];
            const key_val = metricOf(self.entries[key_idx], self.sort_by);
            var j = i;
            while (j > 0 and metricOf(self.entries[order[j - 1]], self.sort_by) < key_val) : (j -= 1) {
                order[j] = order[j - 1];
            }
            order[j] = key_idx;
        }
        return order[clamped];
    }

    fn bodyArea(self: ConversationTable, area: Rect) Rect {
        const has_hdr = self.show_header and area.height > 1;
        return if (has_hdr) .init(area.x, area.y + 1, area.width, area.height - 1) else area;
    }

    pub fn handleKey(self: *ConversationTable, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.tab) or key.matches(']', .{})) {
            self.proto = switch (self.proto) {
                .tcp => .udp,
                .udp => .ip,
                .ip => .ipv6,
                .ipv6 => .eth,
                .eth => .tcp,
            };
            return true;
        }
        if (key.matches('[', .{})) {
            self.proto = switch (self.proto) {
                .tcp => .eth,
                .udp => .tcp,
                .ip => .udp,
                .ipv6 => .ip,
                .eth => .ipv6,
            };
            return true;
        }
        if (key.matches('s', .{})) {
            self.sort_by = switch (self.sort_by) {
                .total_bytes => .total_packets,
                .total_packets => .duration,
                .duration => .a_to_b_bytes,
                .a_to_b_bytes => .total_bytes,
            };
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_directional = !self.show_directional;
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        if (key.is(.enter)) {
            self.filter_requested = self.sortedEntryIndex(@min(self.selected, n - 1));
            return true;
        }
        return rows.handleKey(self, key, n, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *ConversationTable, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (self.show_header and area.height > 1 and event.isLeft(.press) and event.row == area.y) {
            // Clicking header cycles protocol tab.
            self.proto = switch (self.proto) {
                .tcp => .udp,
                .udp => .ip,
                .ip => .ipv6,
                .ipv6 => .eth,
                .eth => .tcp,
            };
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        const hit = rows.handleMouse(self, event, self.bodyArea(area), n);
        if (hit == .row and event.clicks == 2) {
            self.filter_requested = self.sortedEntryIndex(hit.row);
        }
        return hit != .none;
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

    pub fn render(self: ConversationTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        const act_st = self.active_style.over(self.style);
        const tx_st = self.tx_accent_style.over(self.style);
        const rx_st = self.rx_info_style.over(self.style);
        const hvy_st = self.heavy_warning_style.over(self.style);

        const n = self.entries.len;
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, sortLabel(self.sort_by), 6, meta, buf);
            hdr = rows.rightFmt(hdr, 6, "{d} flows", .{n}, hdr_st, buf);

            const protos = [_]ConversationProto{ .tcp, .udp, .ip, .ipv6, .eth };
            for (protos) |p| {
                if (hdr.isEmpty()) break;
                var tbuf: [12]u8 = undefined;
                if (p == self.proto) {
                    const tab = std.fmt.bufPrint(&tbuf, "[{s}] ", .{protoLabel(p)}) catch "";
                    hdr = rows.left(hdr, tab, act_st, buf);
                } else {
                    const tab = std.fmt.bufPrint(&tbuf, "{s} ", .{protoLabel(p)}) catch "";
                    hdr = rows.left(hdr, tab, meta, buf);
                }
            }
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        if (n == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const top = rows.viewport(self, n, body.height).reveal(sel);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const rank = top + r;
            const entry = self.entries[self.sortedEntryIndex(rank)];
            const is_sel = (rank == sel) and self.focused;
            const y = body.y + r;
            const row_rect: Rect = .init(body.x, y, body.width, 1);
            const sel_st = self.selected_style.over(self.style);
            if (is_sel) buf.fill(row_rect, " ", sel_st);

            var rem = row_rect;
            rem = rows.left(rem, if (is_sel) "▸ " else "  ", if (is_sel) sel_st else self.style, buf);

            if (self.show_duration) {
                if (entry.duration_ms >= 1000) {
                    rem = rows.rightFmt(
                        rem,
                        10,
                        "{d}.{d}s",
                        .{ entry.duration_ms / 1000, (entry.duration_ms % 1000) / 100 },
                        if (is_sel) sel_st else meta,
                        buf,
                    );
                } else {
                    rem = rows.rightFmt(rem, 10, "{d}ms", .{entry.duration_ms}, if (is_sel) sel_st else meta, buf);
                }
            }

            var bbuf: [20]u8 = undefined;
            const btxt = fmtBytes(entry.totalBytes(), &bbuf);
            const tot_st = if (is_sel) sel_st else if (entry.totalBytes() >= 64 * 1024) hvy_st else rx_st;
            rem = rows.rightFmt(rem, 8, "{d}p {s}", .{ entry.totalPackets(), btxt }, tot_st, buf);

            if (self.show_directional) {
                rem = rows.rightFmt(
                    rem,
                    10,
                    "{d}→/←{d}",
                    .{ entry.pkts_a_to_b, entry.pkts_b_to_a },
                    if (is_sel) sel_st else tx_st,
                    buf,
                );
            }

            var pbuf: [128]u8 = undefined;
            const pair = std.fmt.bufPrint(&pbuf, "{s} <-> {s}", .{ entry.addr_a, entry.addr_b }) catch entry.addr_a;
            rows.cut(rem, pair, if (is_sel) sel_st else self.label_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "conversation table sorts flows, cycles protocol tabs, and emits filter request" {
    var ct: ConversationTable = .{
        .entries = &.{
            .{ .addr_a = "10.0.4.12:54322", .addr_b = "10.0.0.10:443", .pkts_a_to_b = 12, .bytes_a_to_b = 2400, .pkts_b_to_a = 18, .bytes_b_to_a = 14200, .duration_ms = 840 },
            .{ .addr_a = "10.0.4.19:51100", .addr_b = "10.0.0.22:5432", .pkts_a_to_b = 40, .bytes_a_to_b = 18400, .pkts_b_to_a = 52, .bytes_b_to_a = 96000, .duration_ms = 210 },
        },
    };
    const area: Rect = .init(0, 0, 76, 5);
    // Default sort by total_bytes puts entry 1 first.
    try testing.expectEqual(@as(usize, 1), ct.sortedEntryIndex(0));

    // Press `s` twice to sort by duration: entry 0 (840ms) moves to rank 0.
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 's' } }, area));
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 's' } }, area));
    try testing.expectEqual(ConversationSort.duration, ct.sort_by);
    try testing.expectEqual(@as(usize, 0), ct.sortedEntryIndex(0));

    // Tab switches TCP -> UDP.
    try testing.expect(ct.handleKey(.{ .code = .tab }, area));
    try testing.expectEqual(ConversationProto.udp, ct.proto);

    try testing.expect(ct.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 0), ct.takeFilterRequest());

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    ct.render(area, &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, ConversationTable{}, "N");
}
