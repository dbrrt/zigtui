//! `PacketList`: Wireshark-style PSML packet summary table with customizable
//! columns, per-packet coloring rules, bookmark badges, and live-capture follow.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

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
    pub fn takeInspect(self: *PacketList) ?usize {
        return rows.take(&self.inspect_requested);
    }

    /// Currently highlighted packet row, if any.
    pub fn selectedPacket(self: PacketList) ?PacketListRow {
        if (self.packets.len == 0) return null;
        return self.packets[@min(self.selected, self.packets.len - 1)];
    }

    /// Number of marked packets in `self.packets`.
    pub fn markedCount(self: PacketList) usize {
        var count: usize = 0;
        for (self.packets) |pkt| {
            if (pkt.mark != 0) count += 1;
        }
        return count;
    }

    /// Moves selection to `index` and reveals it within a body of `body_height` rows.
    pub fn selectIndex(self: *PacketList, index: usize, body_height: u16) void {
        if (self.packets.len == 0) return;
        self.selected = @min(index, self.packets.len - 1);
        self.offset = rows.viewport(self, self.packets.len, body_height).reveal(self.selected);
    }

    fn headerRows(self: PacketList, area: Rect) u16 {
        if (!self.show_header or area.height <= 1) return 0;
        return if (area.height >= 3) 2 else 1;
    }

    fn bodyArea(self: PacketList, area: Rect) Rect {
        const hdr = self.headerRows(area);
        return if (area.height > hdr) .init(area.x, area.y + hdr, area.width, area.height - hdr) else .init(area.x, area.y, 0, 0);
    }

    pub fn handleKey(self: *PacketList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.live_follow = !self.live_follow;
            if (self.live_follow and self.packets.len > 0) {
                self.selectIndex(self.packets.len - 1, self.bodyArea(area).height);
            }
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_marks = !self.show_marks;
            return true;
        }
        const n = self.packets.len;
        if (n == 0) return false;
        const body_h = self.bodyArea(area).height;
        if (key.matches('g', .{})) {
            self.live_follow = false;
            self.selectIndex(0, body_h);
            return true;
        }
        if (key.matches('G', .{ .shift = true }) or key.matches('G', .{})) {
            self.selectIndex(n - 1, body_h);
            return true;
        }
        if (key.is(.enter)) {
            self.inspect_requested = @min(self.selected, n - 1);
            return true;
        }
        const prev = self.selected;
        if (rows.handleKey(self, key, n, body_h)) {
            if (self.selected < prev) self.live_follow = false;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PacketList, event: MouseEvent, area: Rect) bool {
        const n = self.packets.len;
        if (n == 0 or area.isEmpty()) return false;
        const hit = rows.handleMouse(self, event, self.bodyArea(area), n);
        if (hit == .scrolled) self.live_follow = false;
        if (hit == .row and event.clicks == 2) {
            self.inspect_requested = hit.row;
        }
        return hit != .none;
    }

    fn cellText(pkt: PacketListRow, col_idx: usize, num_buf: *[16]u8, len_buf: *[16]u8) []const u8 {
        if (col_idx < pkt.cells.len) return pkt.cells[col_idx];
        return switch (col_idx) {
            0 => std.fmt.bufPrint(num_buf, "{d}", .{pkt.number}) catch "",
            1 => pkt.timestamp,
            2 => pkt.source,
            3 => pkt.destination,
            4 => pkt.protocol,
            5 => std.fmt.bufPrint(len_buf, "{d}", .{pkt.length}) catch "",
            6 => pkt.info,
            else => "",
        };
    }

    fn drawCell(row: Rect, str: []const u8, width: u16, right_align: bool, is_last: bool, st: Style, buf: *Buffer) Rect {
        if (row.isEmpty()) return row;
        if (is_last or width >= row.width) {
            rows.cut(row, str, st, buf);
            return .init(row.right(), row.y, 0, 1);
        }
        const cell_w: u16 = @max(width, 1);
        const cell_rect: Rect = .init(row.x, row.y, cell_w, 1);
        if (right_align and str.len < cell_w) {
            const pad: u16 = cell_w - @as(u16, @intCast(str.len));
            _ = buf.setString(cell_rect.x + pad, cell_rect.y, str, cell_w - pad, st);
        } else {
            rows.cut(cell_rect, str, st, buf);
        }
        const step: u16 = @min(row.width, cell_w +| 1);
        return .init(row.x + step, row.y, row.width - step, 1);
    }

    pub fn render(self: PacketList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        const live_st = self.live_success_style.over(self.style);
        const mark_st = self.mark_accent_style.over(self.style);
        const proto_st = self.proto_info_style.over(self.style);

        const n = self.packets.len;
        const total = @max(self.total_packets, n);
        const hdr_rows = self.headerRows(area);

        if (hdr_rows >= 1) {
            var top_bar = rows.rowRect(area, 0);
            top_bar = rows.right(
                top_bar,
                if (self.live_follow) "[LIVE]" else "[CAPT]",
                4,
                if (self.live_follow) live_st else meta,
                buf,
            );
            top_bar = rows.rightFmt(top_bar, 4, "{d} pkts", .{total}, meta, buf);
            rows.cut(top_bar, self.title, hdr_st, buf);
        }

        if (hdr_rows >= 2) {
            var col_row = rows.rowRect(area, 1);
            const lead_w: u16 = if (self.show_marks) 4 else 2;
            if (col_row.width > lead_w) {
                if (self.show_marks) {
                    _ = buf.setString(col_row.x + 2, col_row.y, "M", 1, meta);
                }
                col_row = .init(col_row.x + lead_w, col_row.y, col_row.width - lead_w, 1);
                const cols = if (self.columns.len > 0) self.columns else &default_columns;
                for (cols, 0..) |col, ci| {
                    if (col_row.isEmpty()) break;
                    const clamped_w: u16 = @min(col.width, 64);
                    col_row = drawCell(col_row, col.title, clamped_w, col.right_align, ci + 1 == cols.len, hdr_st, buf);
                }
            }
        } else if (!self.show_header and self.live_follow and area.width >= 2) {
            // Keep live_follow visible even when header is hidden (1-cell glyph).
            _ = buf.setCell(area.right() - 1, area.y, "▼", live_st);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        if (n == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = if (self.live_follow) n - 1 else @min(self.selected, n - 1);
        const vp = rows.viewport(self, n, body.height);
        const top = if (self.live_follow) n -| body.height else vp.reveal(sel);
        const cols = if (self.columns.len > 0) self.columns else &default_columns;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pkt = self.packets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;
            const row_area: Rect = .init(body.x, y, body.width, 1);

            var row_base = self.label_style.over(self.style);
            if (!pkt.fg.eql(.default)) row_base.fg = pkt.fg;
            if (!pkt.bg.eql(.default)) row_base.bg = pkt.bg;
            const st = if (is_sel) self.selected_style.over(row_base) else row_base;
            buf.fill(row_area, " ", st);

            _ = buf.setCell(body.x, y, if (is_sel) "▸" else " ", st);
            const lead_w: u16 = if (self.show_marks) 4 else 2;
            if (self.show_marks and body.width >= 3) {
                const m = pkt.mark;
                if (m >= 0x21 and m < 0x7f) {
                    const m_st = if (is_sel) st else mark_st.over(row_base);
                    _ = buf.setString(body.x + 2, y, &.{m}, 1, m_st);
                } else {
                    _ = buf.setCell(body.x + 2, y, "·", if (is_sel) st else meta.over(row_base));
                }
            }
            if (body.width <= lead_w) continue;

            var rem: Rect = .init(body.x + lead_w, y, body.width - lead_w, 1);
            var num_buf: [16]u8 = undefined;
            var len_buf: [16]u8 = undefined;
            for (cols, 0..) |col, ci| {
                if (rem.isEmpty()) break;
                const val = cellText(pkt, ci, &num_buf, &len_buf);
                const is_proto = (pkt.cells.len == 0 and ci == 4);
                const cell_st = if (is_sel)
                    st
                else if (is_proto and pkt.fg.eql(.default))
                    proto_st.over(row_base)
                else
                    st;
                const clamped_w: u16 = @min(col.width, 64);
                rem = drawCell(rem, val, clamped_w, col.right_align, ci + 1 == cols.len, cell_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "packet list navigates packets, applies coloring rules, marks, and live follow" {
    var pl: PacketList = .{
        .packets = &.{
            .{ .number = 1, .timestamp = "0.000000", .source = "10.0.4.12", .destination = "10.0.0.10", .protocol = "TCP", .length = 74, .info = "54322 -> 443 [SYN]", .mark = 'a' },
            .{ .number = 2, .timestamp = "0.001420", .source = "10.0.0.10", .destination = "10.0.4.12", .protocol = "TCP", .length = 74, .info = "443 -> 54322 [SYN, ACK]", .fg = .black, .bg = .green },
            .{ .number = 3, .timestamp = "0.003810", .source = "10.0.4.12", .destination = "10.0.0.10", .protocol = "TLSv1.3", .length = 517, .info = "Client Hello (SNI=pos.bistro.paris)" },
        },
    };
    const area: Rect = .init(0, 0, 78, 6);
    try testing.expectEqual(@as(usize, 1), pl.markedCount());
    try testing.expect(pl.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), pl.selected);
    try testing.expect(pl.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 1), pl.takeInspect());
    try testing.expect(pl.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expect(pl.live_follow);
    try testing.expectEqual(@as(usize, 2), pl.selected);
    try testing.expect(pl.handleKey(.{ .code = .up }, area));
    try testing.expect(!pl.live_follow);
    try testing.expect(pl.handleMouse(.{ .col = 4, .row = 2, .button = .left, .action = .press, .clicks = 2 }, area));
    try testing.expectEqual(@as(?usize, 0), pl.takeInspect());

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    pl.render(area, &buf);
    // Row 1 (y = 3) carries Wireshark green background override.
    try testing.expectEqual(Color.green, buf.getCell(10, 3).style.bg);
    try expectRender(testing.allocator, 0, 0, pl, "");
    try expectRender(testing.allocator, 1, 1, PacketList{}, "N");
}
