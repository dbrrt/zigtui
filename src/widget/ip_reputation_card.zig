//! `IpReputationCard`: source IP threat-intel enrichment card displaying ASN,
//! GeoIP country, reverse PTR, composite abuse score `0..100`, and blocklist feeds.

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

pub const IpFeedHitRow = struct {
    feed_name: []const u8,
    category_label: []const u8 = "scanner",
    confidence_pct: u8 = 90,
    listed: bool = true,
};

pub const IpReputationCard = struct {
    ip_address: []const u8 = "185.220.101.42",
    asn_and_geo: []const u8 = "AS205100 DE",
    ptr_record: []const u8 = "tor-exit-42.relay.net",
    abuse_score: u8 = 88,
    feeds: []const IpFeedHitRow = &.{},
    selected: usize = 0,
    block_requested: ?usize = null,
    show_ptr: bool = true,
    show_confidence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No threat-intel feeds queried",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    suspect_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    malicious_danger_style: Style = Style.default.withFg(.red).withBold(),
    geo_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn listedFeedCount(self: IpReputationCard) usize {
        var count: usize = 0;
        for (self.feeds) |fd| {
            if (fd.listed) count += 1;
        }
        return count;
    }

    pub fn takeBlockRequest(self: *IpReputationCard) ?usize {
        const req = self.block_requested;
        self.block_requested = null;
        return req;
    }

    pub fn handleKey(self: *IpReputationCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_ptr = !self.show_ptr;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_confidence = !self.show_confidence;
            return true;
        }
        const n = self.feeds.len;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.block_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IpReputationCard, event: MouseEvent, area: Rect) bool {
        const n = self.feeds.len;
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
            if (next == cur) self.block_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IpReputationCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.feeds.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.clean_success_style.over(self.style);
        const wrn_st = self.suspect_warning_style.over(self.style);
        const bad_st = self.malicious_danger_style.over(self.style);
        const geo_st = self.geo_info_style.over(self.style);
        const score: u8 = std.math.clamp(self.abuse_score, 0, 100);
        const score_st = if (score >= 70) bad_st else if (score >= 30) wrn_st else ok_st;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "risk:{d}/100 ({d}/{d})",
                .{ score, self.listedFeedCount(), n },
                score_st,
                buf,
            );
            var hbuf: [72]u8 = undefined;
            const htxt = if (self.show_ptr and self.ptr_record.len > 0)
                std.fmt.bufPrint(&hbuf, "{s} [{s}] {s}", .{ self.ip_address, self.asn_and_geo, self.ptr_record }) catch self.ip_address
            else
                std.fmt.bufPrint(&hbuf, "{s} [{s}]", .{ self.ip_address, self.asn_and_geo }) catch self.ip_address;
            rows.cut(hdr, htxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const fd = self.feeds[idx];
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
            if (self.show_confidence) {
                const conf: u8 = std.math.clamp(fd.confidence_pct, 0, 100);
                rem = rows.rightFmt(rem, 6, " conf:{d}%", .{conf}, meta, buf);
            }
            if (fd.category_label.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{fd.category_label}, geo_st, buf);
            }

            rem = rows.left(
                rem,
                if (fd.listed) "✕HIT  " else "✓CLEAN",
                if (fd.listed) bad_st else ok_st,
                buf,
            );
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                fd.feed_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ip reputation card counts listed feeds and toggles ptr and confidence" {
    var irc: IpReputationCard = .{
        .feeds = &.{
            .{ .feed_name = "Spamhaus DROP", .category_label = "botnet", .confidence_pct = 98, .listed = true },
            .{ .feed_name = "GreyNoise RIOT", .category_label = "cdn", .confidence_pct = 100, .listed = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), irc.listedFeedCount());
    try testing.expect(irc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), irc.selected);
    try testing.expect(irc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), irc.takeBlockRequest());
    try testing.expect(irc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!irc.show_ptr);
    try testing.expect(irc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!irc.show_confidence);
    try testing.expect(irc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), irc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    irc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, irc, "");
    try expectRender(testing.allocator, 1, 1, IpReputationCard{}, "N");
}
