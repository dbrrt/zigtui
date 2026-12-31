//! `PortKnockStatus`: ephemeral Bastion / Single-Packet-Authorization (`fwknop`)
//! lease card tracking source IP, unlocked TCP/UDP port, TTL bar, and revoke key.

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

pub const SpaLeaseState = enum {
    open_window,
    closing_soon,
    revoked_closed,
};

pub const PortKnockLeaseRow = struct {
    client_ip: []const u8,
    unlocked_port: []const u8 = "tcp/22",
    principal_tag: []const u8 = "chef-hmac",
    remaining_secs: u16 = 45,
    window_secs: u16 = 60,
    state: SpaLeaseState = .open_window,
};

pub const PortKnockStatus = struct {
    bastion_title: []const u8 = "SPA Bastion: fwknopd (nftables)",
    leases: []const PortKnockLeaseRow = &.{},
    selected: usize = 0,
    revoke_requested: ?usize = null,
    show_bars: bool = true,
    show_principals: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active SPA / port-knock leases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    open_success_style: Style = Style.default.withFg(.green).withBold(),
    closing_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    closed_danger_style: Style = Style.default.withFg(.red).withBold(),
    port_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn openLeaseCount(self: PortKnockStatus) usize {
        var count: usize = 0;
        for (self.leases) |ls| {
            if (ls.state != .revoked_closed and ls.remaining_secs > 0) count += 1;
        }
        return count;
    }

    pub fn takeRevoke(self: *PortKnockStatus) ?usize {
        const req = self.revoke_requested;
        self.revoke_requested = null;
        return req;
    }

    pub fn handleKey(self: *PortKnockStatus, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_principals = !self.show_principals;
            return true;
        }
        const n = self.leases.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.revoke_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PortKnockStatus, event: MouseEvent, area: Rect) bool {
        const n = self.leases.len;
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
            if (next == cur) self.revoke_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PortKnockStatus, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.leases.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const opn_st = self.open_success_style.over(self.style);
        const cls_st = self.closing_warning_style.over(self.style);
        const rev_st = self.closed_danger_style.over(self.style);
        const prt_st = self.port_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const active = self.openLeaseCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} open",
                .{ active, n },
                if (active > 0) opn_st else meta,
                buf,
            );
            rows.cut(hdr, self.bastion_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ls = self.leases[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (ls.state) {
                .open_window => opn_st,
                .closing_soon => cls_st,
                .revoked_closed => rev_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}s", .{ls.remaining_secs}, st_style, buf);

            if (self.show_bars and rem.width > 16) {
                const bw: u16 = 5;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const win: usize = @max(@as(usize, ls.window_secs), 1);
                const rem_clamped: usize = @min(@as(usize, ls.remaining_secs), win);
                const filled: u16 = if (ls.state == .revoked_closed) 0 else @intCast((rem_clamped * bw + win / 2) / win);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) st_style else trk_st,
                    );
                }
            }

            if (self.show_principals and ls.principal_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}] ", .{ls.principal_tag}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{ls.unlocked_port}, prt_st, buf);

            const badge = switch (ls.state) {
                .open_window => "✓OPEN ",
                .closing_soon => "~EXP  ",
                .revoked_closed => "✕SHUT ",
            };
            rem = rows.left(rem, badge, st_style, buf);

            rows.cut(
                rem,
                ls.client_ip,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "port knock status counts open leases and toggles bars and principals" {
    var pks: PortKnockStatus = .{
        .leases = &.{
            .{ .client_ip = "82.64.12.9", .unlocked_port = "tcp/22", .principal_tag = "chef-ed", .remaining_secs = 44, .window_secs = 60, .state = .open_window },
            .{ .client_ip = "91.160.4.2", .unlocked_port = "tcp/5432", .principal_tag = "audit", .remaining_secs = 0, .window_secs = 60, .state = .revoked_closed },
        },
    };
    try testing.expectEqual(@as(usize, 1), pks.openLeaseCount());
    try testing.expect(pks.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pks.selected);
    try testing.expect(pks.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pks.takeRevoke());
    try testing.expect(pks.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!pks.show_bars);
    try testing.expect(pks.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!pks.show_principals);
    try testing.expect(pks.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pks.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pks.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pks, "");
    try expectRender(testing.allocator, 1, 1, PortKnockStatus{}, "N");
}
