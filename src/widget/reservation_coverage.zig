//! `ReservationCoverage`: committed-use / savings-plan coverage and utilization
//! bars alongside on-demand spillover share.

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

pub const CommitmentPoolRow = struct {
    pool_name: []const u8,
    coverage_pct: u8 = 78,
    utilization_pct: u8 = 96,
    spillover_label: []const u8 = "$1.4k OD",
};

pub const ReservationCoverage = struct {
    title: []const u8 = "RI & Savings Plan Coverage",
    target_coverage_pct: u8 = 75,
    pools: []const CommitmentPoolRow = &.{},
    selected: usize = 0,
    purchase_requested: ?usize = null,
    show_utilization: bool = true,
    show_spillover: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commitment pools tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    covered_success_style: Style = Style.default.withFg(.green).withBold(),
    low_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    underutil_danger_style: Style = Style.default.withFg(.red).withBold(),
    pool_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn underCoveredCount(self: ReservationCoverage) usize {
        var count: usize = 0;
        for (self.pools) |pl| {
            if (pl.coverage_pct < self.target_coverage_pct) count += 1;
        }
        return count;
    }

    pub fn takePurchase(self: *ReservationCoverage) ?usize {
        const p = self.purchase_requested;
        self.purchase_requested = null;
        return p;
    }

    pub fn handleKey(self: *ReservationCoverage, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_utilization = !self.show_utilization;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_spillover = !self.show_spillover;
            return true;
        }
        const n = self.pools.len;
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
            self.purchase_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ReservationCoverage, event: MouseEvent, area: Rect) bool {
        const n = self.pools.len;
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
            if (next == cur) self.purchase_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReservationCoverage, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pools.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cov_st = self.covered_success_style.over(self.style);
        const low_st = self.low_warning_style.over(self.style);
        const bad_st = self.underutil_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const gaps = self.underCoveredCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "target {d}% · {d} low",
                .{ @min(self.target_coverage_pct, 100), gaps },
                if (gaps > 0) low_st else cov_st,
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
            const pl = self.pools[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const cov = @min(pl.coverage_pct, 100);
            const util = @min(pl.utilization_pct, 100);
            const bar_st = if (util < 80) bad_st else if (cov < self.target_coverage_pct) low_st else cov_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_spillover) {
                rem = rows.rightFmt(rem, 6, " {s}", .{pl.spillover_label}, meta, buf);
            }
            if (self.show_utilization) {
                rem = rows.rightFmt(rem, 6, " u:{d}%", .{util}, if (util < 80) bad_st else cov_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{cov}, bar_st, buf);

            if (rem.width > 12) {
                const bw: u16 = 6;
                const filled: u16 = @intCast((@as(u32, bw) * cov) / 100);
                const bx = rem.x + rem.width - bw;
                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    _ = buf.setCell(bx + c, y, if (c < filled) "█" else "░", if (c < filled) bar_st else trk_st);
                }
                rem.width -= (bw + 1);
            }

            rows.cut(
                rem,
                pl.pool_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "reservation coverage detects under covered commitment pools and toggles spillover" {
    var rc: ReservationCoverage = .{
        .target_coverage_pct = 75,
        .pools = &.{
            .{ .pool_name = "Compute SP (eu)", .coverage_pct = 84, .utilization_pct = 98, .spillover_label = "$920 OD" },
            .{ .pool_name = "RDS RI (recipes)", .coverage_pct = 60, .utilization_pct = 100, .spillover_label = "$3.1k OD" },
        },
    };
    try testing.expectEqual(@as(usize, 1), rc.underCoveredCount());
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rc.takePurchase());
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!rc.show_utilization);
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!rc.show_spillover);
    try testing.expect(rc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, ReservationCoverage{}, "N");
}
