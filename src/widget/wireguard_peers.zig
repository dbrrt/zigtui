//! `WireguardPeers`: WireGuard VPN tunnel peers card displaying public-key
//! prefix, allowed CIDRs, latest handshake age, and RX/TX MiB counters.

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

pub const WgPeerEntry = struct {
    peer_alias: []const u8,
    pubkey_short: []const u8,
    allowed_ips: []const u8,
    handshake_age_s: u32 = 24,
    rx_mib: u32 = 0,
    tx_mib: u32 = 0,
};

pub const WireguardPeers = struct {
    interface_title: []const u8 = "wg0: bistro-mesh (:51820)",
    stale_handshake_s: u32 = 180,
    peers: []const WgPeerEntry = &.{},
    selected: usize = 0,
    rekey_requested: ?usize = null,
    show_traffic: bool = true,
    show_pubkeys: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No WireGuard tunnel peers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_success_style: Style = Style.default.withFg(.green),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ip_info_style: Style = Style.default.withFg(.cyan),
    key_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stalePeerCount(self: WireguardPeers) usize {
        var count: usize = 0;
        for (self.peers) |pr| {
            if (pr.handshake_age_s >= self.stale_handshake_s) count += 1;
        }
        return count;
    }

    pub fn takeRekey(self: *WireguardPeers) ?usize {
        const req = self.rekey_requested;
        self.rekey_requested = null;
        return req;
    }

    pub fn handleKey(self: *WireguardPeers, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_traffic = !self.show_traffic;
            return true;
        }
        if (key.matches('g', .{})) {
            self.show_pubkeys = !self.show_pubkeys;
            return true;
        }
        const n = self.peers.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.rekey_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WireguardPeers, event: MouseEvent, area: Rect) bool {
        const n = self.peers.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.rekey_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WireguardPeers, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.peers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.fresh_success_style.over(self.style);
        const stl_st = self.stale_warning_style.over(self.style);
        const ip_st = self.ip_info_style.over(self.style);
        const key_st = self.key_accent_style.over(self.style);
        const stale = self.stalePeerCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} peers | {d} stale",
                .{ n, stale },
                if (stale > 0) stl_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.interface_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pr = self.peers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_stale = pr.handshake_age_s >= self.stale_handshake_s;
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            rem = rows.rightFmt(
                rem,
                6,
                " hs:{d}s",
                .{pr.handshake_age_s},
                if (is_stale) stl_st else ok_st,
                buf,
            );
            if (self.show_traffic) {
                rem = rows.rightFmt(rem, 6, " {d}/{d}M", .{ pr.rx_mib, pr.tx_mib }, meta, buf);
            }
            rem = rows.rightFmt(rem, 8, " {s}", .{pr.allowed_ips}, ip_st, buf);

            if (self.show_pubkeys and pr.pubkey_short.len > 0) {
                var kbuf: [20]u8 = undefined;
                const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{pr.pubkey_short}) catch "";
                rem = rows.left(rem, ktxt, key_st, buf);
            }

            rows.cut(
                rem,
                pr.peer_alias,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "wireguard peers flags stale handshakes and toggles traffic and pubkeys" {
    var wg: WireguardPeers = .{
        .peers = &.{
            .{ .peer_alias = "lyon-cellar", .pubkey_short = "xK9a..2P", .allowed_ips = "10.44.2.0/24", .handshake_age_s = 38, .rx_mib = 142, .tx_mib = 89 },
            .{ .peer_alias = "roastery-van", .pubkey_short = "mQ4e..8L", .allowed_ips = "10.44.9.2/32", .handshake_age_s = 410, .rx_mib = 12, .tx_mib = 4 },
        },
    };
    try testing.expectEqual(@as(usize, 1), wg.stalePeerCount());
    try testing.expect(wg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wg.selected);
    try testing.expect(wg.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wg.takeRekey());
    try testing.expect(wg.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!wg.show_traffic);
    try testing.expect(wg.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!wg.show_pubkeys);
    try testing.expect(wg.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wg, "");
    try expectRender(testing.allocator, 1, 1, WireguardPeers{}, "N");
}
