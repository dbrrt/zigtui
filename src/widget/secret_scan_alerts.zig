//! `SecretScanAlerts`: leaked-credential findings table showing pattern kind,
//! commit hash, file line, revocation state, and bypass reason.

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

pub const SecretRevokeState = enum {
    active,
    revoked,
    bypassed,
};

pub const SecretAlertRow = struct {
    pattern_kind: []const u8,
    commit_hash: []const u8 = "",
    location: []const u8 = "",
    state: SecretRevokeState = .active,
    bypass_reason: []const u8 = "",
};

pub const SecretScanAlerts = struct {
    title: []const u8 = "Secret Scan Alerts",
    alerts: []const SecretAlertRow = &.{},
    selected: usize = 0,
    revoke_requested: ?usize = null,
    show_bypass: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No leaked credentials detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_danger_style: Style = Style.default.withFg(.red).withBold(),
    revoked_success_style: Style = Style.default.withFg(.green).withBold(),
    bypass_warning_style: Style = Style.default.withFg(.yellow),
    commit_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: SecretScanAlerts) usize {
        var count: usize = 0;
        for (self.alerts) |a| {
            if (a.state == .active) count += 1;
        }
        return count;
    }

    pub fn takeRevoke(self: *SecretScanAlerts) ?usize {
        const r = self.revoke_requested;
        self.revoke_requested = null;
        return r;
    }

    pub fn stateBadge(st: SecretRevokeState) []const u8 {
        return switch (st) {
            .active => "✕ ACTIVE",
            .revoked => "✓ REVOKED",
            .bypassed => "~ BYPASS",
        };
    }

    pub fn handleKey(self: *SecretScanAlerts, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bypass = !self.show_bypass;
            return true;
        }
        const n = self.alerts.len;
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

    pub fn handleMouse(self: *SecretScanAlerts, event: MouseEvent, area: Rect) bool {
        const n = self.alerts.len;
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

    pub fn render(self: SecretScanAlerts, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.alerts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_danger_style.over(self.style);
        const rev_st = self.revoked_success_style.over(self.style);
        const byp_st = self.bypass_warning_style.over(self.style);
        const cmt_st = self.commit_info_style.over(self.style);
        const active = self.activeCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} active / {d} total",
                .{ active, n },
                if (active > 0) act_st else rev_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const al = self.alerts[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (al.state) {
                .active => act_st,
                .revoked => rev_st,
                .bypassed => byp_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, " [{s}]", .{stateBadge(al.state)}, st_style, buf);
            if (self.show_bypass and al.bypass_reason.len > 0) {
                rem = rows.rightFmt(rem, 4, " ({s})", .{al.bypass_reason}, byp_st, buf);
            }

            rem = rows.left(
                rem,
                al.pattern_kind,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            if (al.commit_hash.len > 0) {
                var cbuf: [20]u8 = undefined;
                const ctxt = std.fmt.bufPrint(&cbuf, " @{s}", .{al.commit_hash}) catch "";
                rem = rows.left(rem, ctxt, cmt_st, buf);
            }
            if (al.location.len > 0) {
                var lbuf: [40]u8 = undefined;
                const ltxt = std.fmt.bufPrint(&lbuf, " {s}", .{al.location}) catch "";
                rows.cut(rem, ltxt, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "secret scan alerts counts active leaks and requests revocation" {
    var ssa: SecretScanAlerts = .{
        .alerts = &.{
            .{ .pattern_kind = "STRIPE-KEY", .commit_hash = "9f1a4c", .location = "pos.zig:42", .state = .active },
            .{ .pattern_kind = "HMAC-TOKEN", .commit_hash = "3b82d1", .location = "test.zig:11", .state = .bypassed, .bypass_reason = "fixture" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ssa.activeCount());
    try testing.expect(ssa.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ssa.selected);
    try testing.expect(ssa.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), ssa.takeRevoke());
    try testing.expect(ssa.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ssa.show_bypass);
    try testing.expect(ssa.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ssa.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ssa.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ssa, "");
    try expectRender(testing.allocator, 1, 1, SecretScanAlerts{}, "N");
}
