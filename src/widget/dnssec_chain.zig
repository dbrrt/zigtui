//! `DnssecChain`: `DNSKEY` -> `DS` -> `RRSIG` chain-of-trust verifier walking
//! root `.` -> TLD -> authoritative zone records with key tag and algorithm.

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

pub const DnssecValStatus = enum {
    secure_ad,
    unsigned_insecure,
    bogus_servfail,
};

pub const DnssecZoneLinkRow = struct {
    zone_name: []const u8,
    rr_summary: []const u8 = "DS->DNSKEY",
    algo_label: []const u8 = "ECDSAP256",
    key_tag: u16 = 20326,
    status: DnssecValStatus = .secure_ad,
};

pub const DnssecChain = struct {
    qname_title: []const u8 = "DNSSEC AD Chain: pos.bistro.paris.",
    links: []const DnssecZoneLinkRow = &.{},
    selected: usize = 0,
    reverify_requested: ?usize = null,
    show_key_tags: bool = true,
    show_algos: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DNSSEC delegation links",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    secure_success_style: Style = Style.default.withFg(.green).withBold(),
    insecure_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bogus_danger_style: Style = Style.default.withFg(.red).withBold(),
    rr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn statusBadge(st: DnssecValStatus) []const u8 {
        return switch (st) {
            .secure_ad => "✓AD   ",
            .unsigned_insecure => "~INSEC",
            .bogus_servfail => "✕BOGUS",
        };
    }

    pub fn bogusLinkCount(self: DnssecChain) usize {
        var count: usize = 0;
        for (self.links) |lk| {
            if (lk.status == .bogus_servfail) count += 1;
        }
        return count;
    }

    pub fn takeReverify(self: *DnssecChain) ?usize {
        const req = self.reverify_requested;
        self.reverify_requested = null;
        return req;
    }

    pub fn handleKey(self: *DnssecChain, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('k', .{ .ctrl = true }) or key.matches('t', .{})) {
            self.show_key_tags = !self.show_key_tags;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_algos = !self.show_algos;
            return true;
        }
        const n = self.links.len;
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
            self.reverify_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DnssecChain, event: MouseEvent, area: Rect) bool {
        const n = self.links.len;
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
            if (next == cur) self.reverify_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DnssecChain, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.links.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.secure_success_style.over(self.style);
        const wrn_st = self.insecure_warning_style.over(self.style);
        const bad_st = self.bogus_danger_style.over(self.style);
        const rr_st = self.rr_info_style.over(self.style);
        const bogus = self.bogusLinkCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} hops | {d} bogus",
                .{ n, bogus },
                if (bogus > 0) bad_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.qname_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lk = self.links[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (lk.status) {
                .secure_ad => ok_st,
                .unsigned_insecure => wrn_st,
                .bogus_servfail => bad_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_key_tags) {
                rem = rows.rightFmt(rem, 6, " tag:{d}", .{lk.key_tag}, meta, buf);
            }
            if (self.show_algos and lk.algo_label.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{lk.algo_label}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{lk.rr_summary}, rr_st, buf);

            rem = rows.left(rem, statusBadge(lk.status), st_style, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                lk.zone_name,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (lk.status == .bogus_servfail)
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

test "dnssec chain counts bogus links and toggles key tags and algos" {
    var dc: DnssecChain = .{
        .links = &.{
            .{ .zone_name = ". (root)", .rr_summary = "KSK->ZSK", .algo_label = "RSASHA256", .key_tag = 20326, .status = .secure_ad },
            .{ .zone_name = "bistro.paris.", .rr_summary = "RRSIG exp", .algo_label = "ECDSAP256", .key_tag = 44112, .status = .bogus_servfail },
        },
    };
    try testing.expectEqual(@as(usize, 1), dc.bogusLinkCount());
    try testing.expect(dc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dc.selected);
    try testing.expect(dc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dc.takeReverify());
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!dc.show_key_tags);
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!dc.show_algos);
    try testing.expect(dc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dc, "");
    try expectRender(testing.allocator, 1, 1, DnssecChain{}, "N");
}
