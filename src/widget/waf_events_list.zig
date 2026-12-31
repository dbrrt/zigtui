//! `WafEventsList`: Web-Application Firewall block/challenge stream grouping
//! OWASP CRS rule ID, client ASN, matched attack payload, and enforcement action.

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

pub const WafActionKind = enum {
    blocked_403,
    js_challenge,
    rate_limited,
    logged_only,
};

pub const WafEventRow = struct {
    owasp_rule_id: []const u8,
    client_asn: []const u8 = "AS13335",
    matched_snippet: []const u8,
    action: WafActionKind = .blocked_403,
};

pub const WafEventsList = struct {
    policy_title: []const u8 = "WAF CRS 4.0: bistro.paris",
    events: []const WafEventRow = &.{},
    selected: usize = 0,
    rule_tune_requested: ?usize = null,
    show_asn: bool = true,
    show_rule_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No WAF enforcement events",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    challenge_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    log_info_style: Style = Style.default.withFg(.cyan),
    clean_success_style: Style = Style.default.withFg(.green),
    rule_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn actionBadge(act: WafActionKind) []const u8 {
        return switch (act) {
            .blocked_403 => "✕BLOCK",
            .js_challenge => "~CHAL ",
            .rate_limited => "▪RATE ",
            .logged_only => "•LOG  ",
        };
    }

    pub fn blockedCount(self: WafEventsList) usize {
        var count: usize = 0;
        for (self.events) |ev| {
            if (ev.action == .blocked_403) count += 1;
        }
        return count;
    }

    pub fn takeRuleTune(self: *WafEventsList) ?usize {
        const req = self.rule_tune_requested;
        self.rule_tune_requested = null;
        return req;
    }

    pub fn handleKey(self: *WafEventsList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_asn = !self.show_asn;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_rule_ids = !self.show_rule_ids;
            return true;
        }
        const n = self.events.len;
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
            self.rule_tune_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WafEventsList, event: MouseEvent, area: Rect) bool {
        const n = self.events.len;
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
            if (next == cur) self.rule_tune_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WafEventsList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const blk_st = self.block_danger_style.over(self.style);
        const chl_st = self.challenge_warning_style.over(self.style);
        const log_st = self.log_info_style.over(self.style);
        const ok_st = self.clean_success_style.over(self.style);
        const rul_st = self.rule_accent_style.over(self.style);
        const blks = self.blockedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} blocked",
                .{ blks, n },
                if (blks > 0) blk_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.policy_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ev = self.events[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const act_st = switch (ev.action) {
                .blocked_403 => blk_st,
                .js_challenge, .rate_limited => chl_st,
                .logged_only => log_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_asn and ev.client_asn.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{ev.client_asn}, meta, buf);
            }
            rem = rows.left(rem, actionBadge(ev.action), act_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            if (self.show_rule_ids and ev.owasp_rule_id.len > 0) {
                var rbuf: [20]u8 = undefined;
                const rtxt = std.fmt.bufPrint(&rbuf, "[{s}] ", .{ev.owasp_rule_id}) catch "";
                rem = rows.left(rem, rtxt, rul_st, buf);
            }

            rows.cut(
                rem,
                ev.matched_snippet,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "waf events list counts blocked requests and toggles asn and rule ids" {
    var wf: WafEventsList = .{
        .events = &.{
            .{ .owasp_rule_id = "942100", .client_asn = "AS4134", .matched_snippet = "' OR 1=1-- in /v2/menus", .action = .blocked_403 },
            .{ .owasp_rule_id = "913100", .client_asn = "AS16509", .matched_snippet = "curl/8.4 scraper", .action = .js_challenge },
        },
    };
    try testing.expectEqual(@as(usize, 1), wf.blockedCount());
    try testing.expect(wf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wf.selected);
    try testing.expect(wf.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wf.takeRuleTune());
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!wf.show_asn);
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!wf.show_rule_ids);
    try testing.expect(wf.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wf.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wf.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wf, "");
    try expectRender(testing.allocator, 1, 1, WafEventsList{}, "N");
}
