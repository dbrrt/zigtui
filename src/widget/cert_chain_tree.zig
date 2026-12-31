//! `CertChainTree`: Root -> Intermediate -> Leaf X.509 trust tree verifying
//! remaining validity days, SAN summary, key algorithm, and OCSP/CRL status.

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

pub const OcspRevokeStatus = enum {
    ocsp_good,
    ocsp_staple_stale,
    revoked_or_expired,
};

pub const CertChainNodeRow = struct {
    depth: u8 = 0,
    subject_cn: []const u8,
    san_or_usage: []const u8 = "CA:TRUE",
    days_remaining: i32 = 90,
    ocsp: OcspRevokeStatus = .ocsp_good,
};

pub const CertChainTree = struct {
    peer_title: []const u8 = "X.509 Chain: pos.bistro.paris:443",
    nodes: []const CertChainNodeRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_ocsp: bool = true,
    show_san: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No X.509 certificate chain",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green).withBold(),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    san_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ocspTag(st: OcspRevokeStatus) []const u8 {
        return switch (st) {
            .ocsp_good => "OCSP:OK",
            .ocsp_staple_stale => "OCSP:~ ",
            .revoked_or_expired => "REVOKED",
        };
    }

    pub fn unhealthyCertCount(self: CertChainTree) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.ocsp != .ocsp_good or nd.days_remaining < 14) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *CertChainTree) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *CertChainTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_ocsp = !self.show_ocsp;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_san = !self.show_san;
            return true;
        }
        const n = self.nodes.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CertChainTree, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CertChainTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.valid_success_style.over(self.style);
        const wrn_st = self.expiring_warning_style.over(self.style);
        const bad_st = self.invalid_danger_style.over(self.style);
        const san_st = self.san_info_style.over(self.style);
        const bad_cnt = self.unhealthyCertCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} certs OK",
                .{ n -| bad_cnt, n },
                if (bad_cnt == 0) ok_st else wrn_st,
                buf,
            );
            rows.cut(hdr, self.peer_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const nd = self.nodes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const days_clamped: i32 = std.math.clamp(nd.days_remaining, -9999, 99999);
            const row_st = if (nd.ocsp == .revoked_or_expired or days_clamped <= 0)
                bad_st
            else if (nd.ocsp == .ocsp_staple_stale or days_clamped < 14)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}d", .{days_clamped}, row_st, buf);
            if (self.show_ocsp) {
                rem = rows.rightFmt(rem, 6, " {s}", .{ocspTag(nd.ocsp)}, row_st, buf);
            }
            if (self.show_san and nd.san_or_usage.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{nd.san_or_usage}, san_st, buf);
            }

            const indent: u8 = @min(nd.depth, 3);
            const prefix: []const u8 = switch (indent) {
                0 => "● ",
                1 => "├─",
                2 => "  └─",
                else => "    └─",
            };
            rem = rows.left(rem, prefix, meta, buf);

            rows.cut(
                rem,
                nd.subject_cn,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cert chain tree flags expiring or stale ocsp certs and toggles columns" {
    var cct: CertChainTree = .{
        .nodes = &.{
            .{ .depth = 0, .subject_cn = "ISRG Root X1", .san_or_usage = "CA", .days_remaining = 3900, .ocsp = .ocsp_good },
            .{ .depth = 1, .subject_cn = "pos.bistro.paris", .san_or_usage = "SAN:3", .days_remaining = 9, .ocsp = .ocsp_staple_stale },
        },
    };
    try testing.expectEqual(@as(usize, 1), cct.unhealthyCertCount());
    try testing.expect(cct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cct.selected);
    try testing.expect(cct.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cct.takeInspect());
    try testing.expect(cct.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!cct.show_ocsp);
    try testing.expect(cct.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!cct.show_san);
    try testing.expect(cct.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cct.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cct, "");
    try expectRender(testing.allocator, 1, 1, CertChainTree{}, "N");
}
