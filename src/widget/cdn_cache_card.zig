//! `CdnCacheCard`: edge PoP cache-status breakdown (`HIT`, `STALE`, `MISS`),
//! hit-ratio progress bar, median TTL badge, and surrogate purge key trigger.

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

pub const CdnPopRow = struct {
    pop_code: []const u8,
    hit_pct: u8 = 92,
    stale_pct: u8 = 4,
    miss_pct: u8 = 4,
    median_ttl_label: []const u8 = "6h",
    surrogate_tag: []const u8 = "menu-v4",
};

pub const CdnCacheCard = struct {
    zone_title: []const u8 = "CDN Edge: cdn.bistro.paris",
    target_hit_pct: u8 = 85,
    pops: []const CdnPopRow = &.{},
    selected: usize = 0,
    purge_requested: ?usize = null,
    show_ttl: bool = true,
    show_surrogate: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CDN edge PoP metrics",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green),
    miss_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ttl_info_style: Style = Style.default.withFg(.cyan),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn coldPopCount(self: CdnCacheCard) usize {
        var count: usize = 0;
        for (self.pops) |pp| {
            if (pp.hit_pct < self.target_hit_pct) count += 1;
        }
        return count;
    }

    pub fn takePurge(self: *CdnCacheCard) ?usize {
        const req = self.purge_requested;
        self.purge_requested = null;
        return req;
    }

    pub fn handleKey(self: *CdnCacheCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_ttl = !self.show_ttl;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_surrogate = !self.show_surrogate;
            return true;
        }
        const n = self.pops.len;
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
            self.purge_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CdnCacheCard, event: MouseEvent, area: Rect) bool {
        const n = self.pops.len;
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
            if (next == cur) self.purge_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CdnCacheCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pops.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hit_st = self.hit_success_style.over(self.style);
        const wrn_st = self.miss_warning_style.over(self.style);
        const ttl_st = self.ttl_info_style.over(self.style);
        const tag_st = self.tag_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const cold = self.coldPopCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} PoPs | {d} cold",
                .{ n, cold },
                if (cold > 0) wrn_st else hit_st,
                buf,
            );
            rows.cut(hdr, self.zone_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pp = self.pops[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const hpct: u8 = std.math.clamp(pp.hit_pct, 0, 100);
            const row_st = if (hpct < self.target_hit_pct) wrn_st else hit_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " H:{d}% S:{d}% M:{d}%",
                .{ hpct, pp.stale_pct, pp.miss_pct },
                row_st,
                buf,
            );

            if (rem.width > 16) {
                const bw: u16 = 5;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const filled: u16 = @intCast((@as(usize, hpct) * bw + 50) / 100);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) row_st else trk_st,
                    );
                }
            }

            if (self.show_ttl) {
                rem = rows.rightFmt(rem, 6, " ttl:{s} ", .{pp.median_ttl_label}, ttl_st, buf);
            }
            if (self.show_surrogate and pp.surrogate_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " #{s}", .{pp.surrogate_tag}, tag_st, buf);
            }

            rows.cut(
                rem,
                pp.pop_code,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cdn cache card counts cold PoPs and toggles ttl and surrogate tags" {
    var cdn: CdnCacheCard = .{
        .pops = &.{
            .{ .pop_code = "CDG-Paris", .hit_pct = 95, .stale_pct = 3, .miss_pct = 2, .median_ttl_label = "8h", .surrogate_tag = "menu-v4" },
            .{ .pop_code = "NRT-Tokyo", .hit_pct = 71, .stale_pct = 9, .miss_pct = 20, .median_ttl_label = "2h", .surrogate_tag = "wine-v2" },
        },
    };
    try testing.expectEqual(@as(usize, 1), cdn.coldPopCount());
    try testing.expect(cdn.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cdn.selected);
    try testing.expect(cdn.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cdn.takePurge());
    try testing.expect(cdn.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cdn.show_ttl);
    try testing.expect(cdn.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!cdn.show_surrogate);
    try testing.expect(cdn.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cdn.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cdn.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cdn, "");
    try expectRender(testing.allocator, 1, 1, CdnCacheCard{}, "N");
}
