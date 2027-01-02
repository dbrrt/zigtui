//! `StreamReassembly`: Wireshark `Follow TCP/UDP Stream` conversational payload
//! viewer with client/server directional turns, ASCII/Hex/Raw views, and packet jump.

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

    pub fn modeTag(m: StreamViewMode) []const u8 {
        return switch (m) {
            .ascii => "[ASCII]",
            .hex_dump => "[HEX]",
            .raw => "[RAW]",
        };
    }

    pub fn filterTag(f: StreamFilterDir) []const u8 {
        return switch (f) {
            .both => "[A<->B]",
            .client_only => "[A->B]",
            .server_only => "[B->A]",
        };
    }

    /// Packet number chosen with Enter to jump the main packet list, once.
    pub fn takeJumpPacket(self: *StreamReassembly) ?u32 {
        return rows.take(&self.jump_packet);
    }

    fn matchesDir(self: StreamReassembly, dir: StreamDirection) bool {
        return switch (self.filter_dir) {
            .both => true,
            .client_only => dir == .client_to_server,
            .server_only => dir == .server_to_client,
        };
    }

    pub fn filteredTurnCount(self: StreamReassembly) usize {
        var count: usize = 0;
        for (self.turns) |t| {
            if (self.matchesDir(t.direction)) count += 1;
        }
        return count;
    }

    pub fn nthFilteredTurn(self: StreamReassembly, target: usize) ?StreamTurn {
        var count: usize = 0;
        for (self.turns) |t| {
            if (!self.matchesDir(t.direction)) continue;
            if (count == target) return t;
            count += 1;
        }
        return null;
    }

    /// Total payload bytes across turns matching `filter_dir`.
    pub fn totalVisibleBytes(self: StreamReassembly) usize {
        var sum: usize = 0;
        for (self.turns) |t| {
            if (self.matchesDir(t.direction)) sum +|= t.payload.len;
        }
        return sum;
    }

    fn bodyArea(self: StreamReassembly, area: Rect) Rect {
        const has_hdr = self.show_header and area.height > 1;
        return if (has_hdr) .init(area.x, area.y + 1, area.width, area.height - 1) else area;
    }

    pub fn handleKey(self: *StreamReassembly, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.view_mode = switch (self.view_mode) {
                .ascii => .hex_dump,
                .hex_dump => .raw,
                .raw => .ascii,
            };
            return true;
        }
        if (key.matches('d', .{})) {
            self.filter_dir = switch (self.filter_dir) {
                .both => .client_only,
                .client_only => .server_only,
                .server_only => .both,
            };
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_turn_headers = !self.show_turn_headers;
            return true;
        }
        const n = self.filteredTurnCount();
        if (n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            if (self.nthFilteredTurn(cur)) |turn| {
                self.jump_packet = turn.packet_number;
                return true;
            }
        }
        return rows.handleKey(self, key, n, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *StreamReassembly, event: MouseEvent, area: Rect) bool {
        const n = self.filteredTurnCount();
        if (n == 0 or area.isEmpty()) return false;
        const hit = rows.handleMouse(self, event, self.bodyArea(area), n);
        if (hit == .row and event.clicks == 2) {
            if (self.nthFilteredTurn(hit.row)) |turn| {
                self.jump_packet = turn.packet_number;
            }
        }
        return hit != .none;
    }

    fn formatPayloadPreview(mode: StreamViewMode, payload: []const u8, out: []u8) []const u8 {
        var pos: usize = 0;
        switch (mode) {
            .ascii => {
                for (payload) |b| {
                    if (pos >= out.len) break;
                    if (b == '\r') continue;
                    out[pos] = if (b == '\n') ' ' else if (b >= 0x20 and b < 0x7f) b else '.';
                    pos += 1;
                }
            },
            .hex_dump => {
                const limit = @min(payload.len, 16);
                for (payload[0..limit], 0..) |b, i| {
                    if (pos + 3 > out.len) break;
                    const hex = std.fmt.bufPrint(out[pos .. pos + 3], "{x:0>2} ", .{b}) catch break;
                    pos += hex.len;
                    if (i == 7 and pos < out.len) {
                        out[pos] = ' ';
                        pos += 1;
                    }
                }
                if (pos + 2 < out.len) {
                    out[pos] = '|';
                    pos += 1;
                    for (payload[0..limit]) |b| {
                        if (pos >= out.len) break;
                        out[pos] = if (b >= 0x20 and b < 0x7f) b else '.';
                        pos += 1;
                    }
                }
            },
            .raw => {
                for (payload) |b| {
                    if (b == '\r') {
                        if (pos + 2 > out.len) break;
                        @memcpy(out[pos .. pos + 2], "\\r");
                        pos += 2;
                    } else if (b == '\n') {
                        if (pos + 2 > out.len) break;
                        @memcpy(out[pos .. pos + 2], "\\n");
                        pos += 2;
                    } else if (b >= 0x20 and b < 0x7f) {
                        if (pos >= out.len) break;
                        out[pos] = b;
                        pos += 1;
                    } else {
                        if (pos + 4 > out.len) break;
                        const esc = std.fmt.bufPrint(out[pos .. pos + 4], "\\x{x:0>2}", .{b}) catch break;
                        pos += esc.len;
                    }
                }
            },
        }
        return out[0..pos];
    }

    pub fn render(self: StreamReassembly, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        const cli_st = self.client_danger_style.over(self.style);
        const srv_st = self.server_info_style.over(self.style);
        const bdg_st = self.turn_badge_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, modeTag(self.view_mode), 4, hdr_st, buf);
            hdr = rows.right(hdr, filterTag(self.filter_dir), 4, meta, buf);
            hdr = rows.rightFmt(hdr, 6, "{d}B", .{self.totalVisibleBytes()}, meta, buf);
            var tbuf: [96]u8 = undefined;
            const title = std.fmt.bufPrint(&tbuf, "{s} ({s} <-> {s})", .{ self.stream_title, self.client_endpoint, self.server_endpoint }) catch self.stream_title;
            rows.cut(hdr, title, hdr_st, buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        const n = self.filteredTurnCount();
        if (n == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const top = rows.viewport(self, n, body.height).reveal(sel);

        var fi: usize = 0;
        var r: u16 = 0;
        for (self.turns) |turn| {
            if (r >= body.height) break;
            if (!self.matchesDir(turn.direction)) continue;
            defer fi += 1;
            if (fi < top) continue;

            const is_sel = (fi == sel) and self.focused;
            const y = body.y + r;
            r += 1;

            const row_rect: Rect = .init(body.x, y, body.width, 1);
            const dir_st = if (turn.direction == .client_to_server) cli_st else srv_st;
            const st = if (is_sel) self.selected_style.over(dir_st) else dir_st;
            if (is_sel) buf.fill(row_rect, " ", st);

            var rem = row_rect;
            rem = rows.left(rem, if (is_sel) "▸ " else "  ", st, buf);
            const arrow = if (turn.direction == .client_to_server) "C->S " else "S->C ";
            rem = rows.left(rem, arrow, st, buf);

            if (self.show_turn_headers) {
                var hbuf: [32]u8 = undefined;
                const htxt = std.fmt.bufPrint(&hbuf, "[#{d} {d}B] ", .{ turn.packet_number, turn.payload.len }) catch "";
                rem = rows.left(rem, htxt, if (is_sel) st else bdg_st, buf);
            }

            var pbuf: [160]u8 = undefined;
            const preview = formatPayloadPreview(self.view_mode, turn.payload, &pbuf);
            rows.cut(rem, preview, st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stream reassembly filters directions, switches ascii/hex/raw modes, and jumps to packet" {
    var sr: StreamReassembly = .{
        .turns = &.{
            .{ .packet_number = 4, .direction = .client_to_server, .payload = "POST /orders HTTP/1.1\r\nHost: bistro\r\n\r\n" },
            .{ .packet_number = 6, .direction = .server_to_client, .payload = "HTTP/1.1 201 Created\r\nContent-Length: 2\r\n\r\nOK" },
        },
    };
    const area: Rect = .init(0, 0, 72, 5);
    try testing.expectEqual(@as(usize, 2), sr.filteredTurnCount());

    // Cycle direction filter: both -> client_only -> server_only.
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'd' } }, area));
    try testing.expectEqual(StreamFilterDir.client_only, sr.filter_dir);
    try testing.expectEqual(@as(usize, 1), sr.filteredTurnCount());

    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'd' } }, area));
    try testing.expectEqual(StreamFilterDir.server_only, sr.filter_dir);
    try testing.expect(sr.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?u32, 6), sr.takeJumpPacket());

    // Cycle view mode: ascii -> hex_dump -> raw.
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'm' } }, area));
    try testing.expectEqual(StreamViewMode.hex_dump, sr.view_mode);

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    sr.render(area, &buf);
    try expectRender(testing.allocator, 0, 0, sr, "");
    try expectRender(testing.allocator, 1, 1, StreamReassembly{}, "N");
}
