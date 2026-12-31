//! `CtLogMonitor`: Certificate Transparency (`RFC 6962`) watch table flagging
//! newly logged certificates against expected CA issuers for monitored domains.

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

pub const CtLogEntryRow = struct {
    domain_san: []const u8,
    issuer_ca: []const u8 = "Let's Encrypt E5",
    ct_log_shard: []const u8 = "Argon2026h1",
    age_label: []const u8 = "4m",
    unexpected_ca: bool = false,
};

pub const CtLogMonitor = struct {
    watch_title: []const u8 = "CT Watch: *.bistro.paris",
    entries: []const CtLogEntryRow = &.{},
    selected: usize = 0,
    alert_ack_requested: ?usize = null,
    show_shards: bool = true,
    show_issuers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CT log certificates matched",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    expected_success_style: Style = Style.default.withFg(.green),
    rogue_danger_style: Style = Style.default.withFg(.red).withBold(),
    issuer_info_style: Style = Style.default.withFg(.cyan),
    shard_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unexpectedIssuerCount(self: CtLogMonitor) usize {
        var count: usize = 0;
        for (self.entries) |en| {
            if (en.unexpected_ca) count += 1;
        }
        return count;
    }

    pub fn takeAlertAck(self: *CtLogMonitor) ?usize {
        const req = self.alert_ack_requested;
        self.alert_ack_requested = null;
        return req;
    }

    pub fn handleKey(self: *CtLogMonitor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_shards = !self.show_shards;
            return true;
        }
        if (key.matches('i', .{})) {
            self.show_issuers = !self.show_issuers;
            return true;
        }
        const n = self.entries.len;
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
            self.alert_ack_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CtLogMonitor, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            if (next == cur) self.alert_ack_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CtLogMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.expected_success_style.over(self.style);
        const bad_st = self.rogue_danger_style.over(self.style);
        const iss_st = self.issuer_info_style.over(self.style);
        const shd_st = self.shard_accent_style.over(self.style);
        const rogues = self.unexpectedIssuerCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} SCTs | {d} rogue",
                .{ n, rogues },
                if (rogues > 0) bad_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.watch_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{en.age_label}, meta, buf);
            if (self.show_shards and en.ct_log_shard.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{en.ct_log_shard}, shd_st, buf);
            }
            if (self.show_issuers and en.issuer_ca.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{en.issuer_ca}, if (en.unexpected_ca) bad_st else iss_st, buf);
            }

            rem = rows.left(
                rem,
                if (en.unexpected_ca) "✕ROGUE " else "✓CAA   ",
                if (en.unexpected_ca) bad_st else ok_st,
                buf,
            );

            rows.cut(
                rem,
                en.domain_san,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (en.unexpected_ca)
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

test "ct log monitor flags unexpected ca issuers and toggles shards and issuers" {
    var ctm: CtLogMonitor = .{
        .entries = &.{
            .{ .domain_san = "pos.bistro.paris", .issuer_ca = "LE-E5", .ct_log_shard = "Argon26", .age_label = "3m", .unexpected_ca = false },
            .{ .domain_san = "pay.bistro.paris", .issuer_ca = "ZeroSSL", .ct_log_shard = "Nimbus26", .age_label = "1m", .unexpected_ca = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), ctm.unexpectedIssuerCount());
    try testing.expect(ctm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ctm.selected);
    try testing.expect(ctm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ctm.takeAlertAck());
    try testing.expect(ctm.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ctm.show_shards);
    try testing.expect(ctm.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!ctm.show_issuers);
    try testing.expect(ctm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ctm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ctm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ctm, "");
    try expectRender(testing.allocator, 1, 1, CtLogMonitor{}, "N");
}
