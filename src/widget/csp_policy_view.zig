//! `CspPolicyView`: Content-Security-Policy directive analyzer highlighting
//! `'nonce-...'`/`'strict-dynamic'` hardening, `'unsafe-inline'`, and CSP reports.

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

pub const CspRiskLevel = enum {
    strict_safe,
    broad_warning,
    unsafe_high,
};

pub const CspDirectiveRow = struct {
    directive_name: []const u8,
    sources_expr: []const u8,
    violation_reports: u32 = 0,
    risk: CspRiskLevel = .strict_safe,
};

pub const CspPolicyView = struct {
    header_name: []const u8 = "Content-Security-Policy (enforce)",
    directives: []const CspDirectiveRow = &.{},
    selected: usize = 0,
    tighten_requested: ?usize = null,
    show_violations: bool = true,
    show_risk_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CSP directives parsed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green).withBold(),
    broad_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unsafe_danger_style: Style = Style.default.withFg(.red).withBold(),
    dir_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn riskBadge(rk: CspRiskLevel) []const u8 {
        return switch (rk) {
            .strict_safe => "✓SAFE ",
            .broad_warning => "~BROAD",
            .unsafe_high => "✕UNSAF",
        };
    }

    pub fn unsafeDirectiveCount(self: CspPolicyView) usize {
        var count: usize = 0;
        for (self.directives) |dr| {
            if (dr.risk == .unsafe_high) count += 1;
        }
        return count;
    }

    pub fn takeTighten(self: *CspPolicyView) ?usize {
        const req = self.tighten_requested;
        self.tighten_requested = null;
        return req;
    }

    pub fn handleKey(self: *CspPolicyView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('v', .{})) {
            self.show_violations = !self.show_violations;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_risk_badges = !self.show_risk_badges;
            return true;
        }
        const n = self.directives.len;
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
            self.tighten_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CspPolicyView, event: MouseEvent, area: Rect) bool {
        const n = self.directives.len;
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
            if (next == cur) self.tighten_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CspPolicyView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.directives.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.safe_success_style.over(self.style);
        const wrn_st = self.broad_warning_style.over(self.style);
        const bad_st = self.unsafe_danger_style.over(self.style);
        const dir_st = self.dir_info_style.over(self.style);
        const bad_cnt = self.unsafeDirectiveCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} dirs | {d} unsafe",
                .{ n, bad_cnt },
                if (bad_cnt > 0) bad_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.header_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const dr = self.directives[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const rk_st = switch (dr.risk) {
                .strict_safe => ok_st,
                .broad_warning => wrn_st,
                .unsafe_high => bad_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_violations) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " rpt:{d}",
                    .{dr.violation_reports},
                    if (dr.violation_reports > 0) wrn_st else meta,
                    buf,
                );
            }
            if (self.show_risk_badges) {
                rem = rows.left(rem, riskBadge(dr.risk), rk_st, buf);
                rem = rows.left(rem, " ", self.style, buf);
            }

            var dbuf: [24]u8 = undefined;
            const dtxt = std.fmt.bufPrint(&dbuf, "{s}: ", .{dr.directive_name}) catch "";
            rem = rows.left(rem, dtxt, dir_st, buf);

            rows.cut(
                rem,
                dr.sources_expr,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (dr.risk == .unsafe_high)
                    bad_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "csp policy view counts unsafe directives and toggles violations and badges" {
    var csp: CspPolicyView = .{
        .directives = &.{
            .{ .directive_name = "script-src", .sources_expr = "'nonce-9f2a' 'strict-dynamic'", .violation_reports = 0, .risk = .strict_safe },
            .{ .directive_name = "style-src", .sources_expr = "'self' 'unsafe-inline'", .violation_reports = 14, .risk = .unsafe_high },
        },
    };
    try testing.expectEqual(@as(usize, 1), csp.unsafeDirectiveCount());
    try testing.expect(csp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), csp.selected);
    try testing.expect(csp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), csp.takeTighten());
    try testing.expect(csp.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!csp.show_violations);
    try testing.expect(csp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!csp.show_risk_badges);
    try testing.expect(csp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), csp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    csp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, csp, "");
    try expectRender(testing.allocator, 1, 1, CspPolicyView{}, "N");
}
