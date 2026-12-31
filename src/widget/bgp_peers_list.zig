//! `BgpPeersList`: BGP neighbor sessions table displaying remote ASN, FSM
//! state (`Established`), received/advertised prefix counts, and session uptime.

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

pub const BgpSessionState = enum {
    established,
    active_retry,
    open_sent,
    idle_admin,
};

pub const BgpNeighborRow = struct {
    neighbor_ip: []const u8,
    remote_asn: u32,
    state: BgpSessionState = .established,
    pfx_rx: u32 = 0,
    pfx_tx: u32 = 0,
    uptime_label: []const u8 = "14d08h",
};

pub const BgpPeersList = struct {
    router_title: []const u8 = "BGP Neighbors (AS65042)",
    peers: []const BgpNeighborRow = &.{},
    selected: usize = 0,
    reset_requested: ?usize = null,
    show_prefixes: bool = true,
    show_uptime: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No BGP neighbor sessions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    established_success_style: Style = Style.default.withFg(.green).withBold(),
    retry_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    asn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: BgpSessionState) []const u8 {
        return switch (st) {
            .established => "✓ESTAB",
            .active_retry => "~ACTIV",
            .open_sent => "~OPENS",
            .idle_admin => "✕IDLE ",
        };
    }

    pub fn establishedCount(self: BgpPeersList) usize {
        var count: usize = 0;
        for (self.peers) |pr| {
            if (pr.state == .established) count += 1;
        }
        return count;
    }

    pub fn takeReset(self: *BgpPeersList) ?usize {
        const req = self.reset_requested;
        self.reset_requested = null;
        return req;
    }

    pub fn handleKey(self: *BgpPeersList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_prefixes = !self.show_prefixes;
            return true;
        }
        if (key.matches('u', .{})) {
            self.show_uptime = !self.show_uptime;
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
            self.reset_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BgpPeersList, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.reset_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BgpPeersList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.peers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const est_st = self.established_success_style.over(self.style);
        const rty_st = self.retry_warning_style.over(self.style);
        const dwn_st = self.down_danger_style.over(self.style);
        const asn_st = self.asn_info_style.over(self.style);
        const up_cnt = self.establishedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} Estab",
                .{ up_cnt, n },
                if (up_cnt == n) est_st else rty_st,
                buf,
            );
            rows.cut(hdr, self.router_title, self.header_style.over(self.style), buf);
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

            const st_style = switch (pr.state) {
                .established => est_st,
                .active_retry, .open_sent => rty_st,
                .idle_admin => dwn_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_uptime) {
                rem = rows.rightFmt(rem, 6, " {s}", .{pr.uptime_label}, meta, buf);
            }
            if (self.show_prefixes) {
                rem = rows.rightFmt(rem, 6, " rx:{d}/tx:{d}", .{ pr.pfx_rx, pr.pfx_tx }, asn_st, buf);
            }

            rem = rows.left(rem, stateBadge(pr.state), st_style, buf);
            var abuf: [20]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, " AS{d} ", .{pr.remote_asn}) catch " ";
            rem = rows.left(rem, atxt, asn_st, buf);

            rows.cut(
                rem,
                pr.neighbor_ip,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bgp peers list counts established sessions and toggles prefixes and uptime" {
    var bgp: BgpPeersList = .{
        .peers = &.{
            .{ .neighbor_ip = "198.51.100.1", .remote_asn = 64512, .state = .established, .pfx_rx = 420, .pfx_tx = 12, .uptime_label = "21d04h" },
            .{ .neighbor_ip = "198.51.100.9", .remote_asn = 64519, .state = .active_retry, .pfx_rx = 0, .pfx_tx = 0, .uptime_label = "00m19s" },
        },
    };
    try testing.expectEqual(@as(usize, 1), bgp.establishedCount());
    try testing.expect(bgp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bgp.selected);
    try testing.expect(bgp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bgp.takeReset());
    try testing.expect(bgp.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!bgp.show_prefixes);
    try testing.expect(bgp.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!bgp.show_uptime);
    try testing.expect(bgp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bgp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bgp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bgp, "");
    try expectRender(testing.allocator, 1, 1, BgpPeersList{}, "N");
}
