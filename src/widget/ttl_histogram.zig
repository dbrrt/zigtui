//! `TtlHistogram`: keyspace expiration distribution buckets alongside eviction
//! rate, expired keys/s, and maxmemory eviction policy badge.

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

pub const TtlBucketRow = struct {
    window_label: []const u8,
    keys_count_label: []const u8 = "420k",
    share_pct: u8 = 25,
    no_expiry: bool = false,
};

pub const TtlHistogram = struct {
    cache_title: []const u8 = "TTL Histogram: redis-session",
    eviction_policy: []const u8 = "allkeys-lru",
    expired_per_sec: u32 = 1840,
    evicted_per_sec: u32 = 0,
    buckets: []const TtlBucketRow = &.{},
    selected: usize = 0,
    scan_requested: ?usize = null,
    show_key_counts: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No TTL buckets sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ttl_success_style: Style = Style.default.withFg(.green),
    persistent_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    eviction_danger_style: Style = Style.default.withFg(.red).withBold(),
    policy_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn persistentSharePct(self: TtlHistogram) u8 {
        var sum: u8 = 0;
        for (self.buckets) |bk| {
            if (bk.no_expiry) sum +|= bk.share_pct;
        }
        return @min(sum, 100);
    }

    pub fn takeScan(self: *TtlHistogram) ?usize {
        const s = self.scan_requested;
        self.scan_requested = null;
        return s;
    }

    pub fn handleKey(self: *TtlHistogram, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_key_counts = !self.show_key_counts;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.buckets.len;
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
            self.scan_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TtlHistogram, event: MouseEvent, area: Rect) bool {
        const n = self.buckets.len;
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
            if (next == cur) self.scan_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TtlHistogram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.buckets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ttl_success_style.over(self.style);
        const per_st = self.persistent_warning_style.over(self.style);
        const evc_st = self.eviction_danger_style.over(self.style);
        const pol_st = self.policy_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "exp:{d}/s ev:{d}/s",
                .{ self.expired_per_sec, self.evicted_per_sec },
                if (self.evicted_per_sec > 0) evc_st else ok_st,
                buf,
            );
            hdr = rows.rightFmt(hdr, 6, " [{s}] ", .{self.eviction_policy}, pol_st, buf);
            rows.cut(hdr, self.cache_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const bk = self.buckets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = std.math.clamp(bk.share_pct, 0, 100);
            const row_st = if (bk.no_expiry) per_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);
            if (self.show_key_counts) {
                rem = rows.rightFmt(rem, 6, " {s}", .{bk.keys_count_label}, meta, buf);
            }
            if (self.show_bars and rem.width >= 16) {
                const filled: usize = (@as(usize, pct) * 10 + 50) / 100;
                var bbuf: [40]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 10) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) row_st else trk_st, buf);
            }

            rem = rows.left(
                rem,
                if (bk.no_expiry) "[!NOEXP] " else "[●TTL]   ",
                row_st,
                buf,
            );
            rows.cut(
                rem,
                bk.window_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ttl histogram tracks persistent key share and toggles bars and counts" {
    var th: TtlHistogram = .{
        .buckets = &.{
            .{ .window_label = "< 5 min", .keys_count_label = "610k", .share_pct = 52 },
            .{ .window_label = "no TTL (pinned)", .keys_count_label = "180k", .share_pct = 18, .no_expiry = true },
        },
    };
    try testing.expectEqual(@as(u8, 18), th.persistentSharePct());
    try testing.expect(th.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), th.selected);
    try testing.expect(th.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), th.takeScan());
    try testing.expect(th.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!th.show_key_counts);
    try testing.expect(th.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!th.show_bars);
    try testing.expect(th.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), th.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    th.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, th, "");
    try expectRender(testing.allocator, 1, 1, TtlHistogram{}, "N");
}
