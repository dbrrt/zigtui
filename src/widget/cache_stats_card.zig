//! `CacheStatsCard`: build and artifact cache summary showing hit ratio `%`,
//! saved CPU minutes, remote bandwidth MB/s, and eviction rate per cache tier.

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

pub const CacheTierMetric = struct {
    tier_name: []const u8,
    hits: u32 = 0,
    misses: u32 = 0,
    saved_cpu_min: u32 = 0,
    bandwidth_mbps: u16 = 0,
    eviction_pct: u8 = 0,
};

pub const CacheStatsCard = struct {
    cache_name: []const u8 = "Build Artifact Cache",
    endpoint: []const u8 = "s3://build-cas",
    tiers: []const CacheTierMetric = &.{},
    selected: usize = 0,
    prune_requested: ?usize = null,
    show_bandwidth: bool = true,
    show_evictions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No build cache metrics",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    miss_danger_style: Style = Style.default.withFg(.red).withBold(),
    net_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hitRatePct(t: CacheTierMetric) u8 {
        const tot: u64 = @as(u64, t.hits) +| t.misses;
        if (tot == 0) return 0;
        return @intCast((@as(u64, t.hits) * 100) / tot);
    }

    pub fn totalSavedCpuMin(self: CacheStatsCard) u64 {
        var sum: u64 = 0;
        for (self.tiers) |t| sum +|= t.saved_cpu_min;
        return sum;
    }

    pub fn takePrune(self: *CacheStatsCard) ?usize {
        const p = self.prune_requested;
        self.prune_requested = null;
        return p;
    }

    pub fn handleKey(self: *CacheStatsCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bandwidth = !self.show_bandwidth;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_evictions = !self.show_evictions;
            return true;
        }
        const n = self.tiers.len;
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
        if (key.is(.enter) or key.matches('x', .{})) {
            self.prune_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CacheStatsCard, event: MouseEvent, area: Rect) bool {
        const n = self.tiers.len;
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
            if (next == cur) self.prune_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CacheStatsCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tiers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hit_st = self.hit_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const mis_st = self.miss_danger_style.over(self.style);
        const net_st = self.net_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "+{d}m saved · {s}",
                .{ self.totalSavedCpuMin(), self.endpoint },
                net_st,
                buf,
            );
            rows.cut(hdr, self.cache_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.tiers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = hitRatePct(tr);
            const r_st = if (pct >= 80) hit_st else if (pct >= 50) wrn_st else mis_st;
            const mark: []const u8 = if (pct >= 80) "✓" else if (pct >= 50) "!" else "✕";

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_evictions) {
                const ev: u8 = @min(tr.eviction_pct, 100);
                rem = rows.rightFmt(rem, 6, " ev:{d}%", .{ev}, if (ev >= 25) wrn_st else meta, buf);
            }
            if (self.show_bandwidth) {
                rem = rows.rightFmt(rem, 6, " {d}MB/s", .{tr.bandwidth_mbps}, net_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " +{d}m", .{tr.saved_cpu_min}, meta, buf);

            var pbuf: [16]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "[{s}{d:>3}%] ", .{ mark, pct }) catch "";
            rem = rows.left(rem, ptxt, r_st, buf);

            if (rem.width > 8) {
                const filled: u16 = @intCast((@as(u32, pct) * 4 + 50) / 100);
                var bi: u16 = 0;
                while (bi < 4) : (bi += 1) {
                    _ = buf.setCell(
                        rem.x + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) r_st else trk_st,
                    );
                }
                _ = buf.setCell(rem.x + 4, y, " ", self.style);
                rem = .init(rem.x + 5, y, rem.width - 5, 1);
            }

            rows.cut(
                rem,
                tr.tier_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cache stats card computes hit rate percentage and sums saved CPU minutes" {
    var cs: CacheStatsCard = .{
        .cache_name = "Zig CAS Cache",
        .endpoint = "s3://bistro-cas",
        .tiers = &.{
            .{ .tier_name = "L1 Local SSD", .hits = 920, .misses = 80, .saved_cpu_min = 145, .bandwidth_mbps = 1800, .eviction_pct = 4 },
            .{ .tier_name = "L2 S3 Remote", .hits = 60, .misses = 20, .saved_cpu_min = 68, .bandwidth_mbps = 240, .eviction_pct = 18 },
        },
    };
    try testing.expectEqual(@as(u8, 92), CacheStatsCard.hitRatePct(cs.tiers[0]));
    try testing.expectEqual(@as(u64, 213), cs.totalSavedCpuMin());
    try testing.expect(cs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cs.selected);
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), cs.takePrune());
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!cs.show_bandwidth);
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!cs.show_evictions);
    try testing.expect(cs.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cs.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cs.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cs, "");
    try expectRender(testing.allocator, 1, 1, CacheStatsCard{}, "N");
}
