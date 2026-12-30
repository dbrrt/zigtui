//! `KpiScorecard`: multi-metric executive scorecard table pairing actual vs
//! target values, bullet progress bar with target tick, and trailing sparkline.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const KpiRow = struct {
    name: []const u8,
    actual: f64,
    target: f64,
    unit: []const u8 = "",
    higher_is_better: bool = true,
    history: []const f64 = &.{},
};

pub const KpiScorecard = struct {
    title: []const u8 = "KPI Scorecard",
    metrics: []const KpiRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No KPIs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_track_success_style: Style = Style.default.withFg(.green).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow),
    off_track_danger_style: Style = Style.default.withFg(.red).withBold(),
    spark_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const sparks = [_][]const u8{ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn attainmentRatio(row: KpiRow) f64 {
        const act = clean(row.actual);
        const tgt = clean(row.target);
        if (@abs(tgt) < 1e-9) return 1.0;
        return if (row.higher_is_better) act / tgt else tgt / @max(1e-9, act);
    }

    fn statusStyle(self: KpiScorecard, row: KpiRow) Style {
        const r = attainmentRatio(row);
        if (r >= 1.0) return self.on_track_success_style.over(self.style);
        if (r >= 0.88) return self.near_warning_style.over(self.style);
        return self.off_track_danger_style.over(self.style);
    }

    pub fn handleKey(self: *KpiScorecard, key: Key) bool {
        const n = self.metrics.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KpiScorecard, event: MouseEvent, area: Rect) bool {
        const n = self.metrics.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: KpiScorecard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.metrics.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const sr = self.metrics[sel];
        var on_track_cnt: usize = 0;
        for (self.metrics) |m| {
            if (attainmentRatio(m) >= 1.0) on_track_cnt += 1;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var abuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} ok ({s}{s})",
                .{
                    on_track_cnt,
                    n,
                    format.compact(clean(sr.actual), &abuf),
                    sr.unit,
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const track_st = self.track_style.over(self.style);
        const spark_st = self.spark_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.metrics[idx];
            const is_sel = (idx == sel) and self.focused;
            const row_y = body.y + r;

            // Cursor column.
            _ = buf.setCell(
                body.x,
                row_y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, row_y, body.width - 2, 1);

            // Trailing sparkline (`<= 8` cols).
            if (m.history.len > 0 and rem.width >= 22) {
                const sp_w: u16 = @intCast(@min(@as(usize, 8), m.history.len));
                const sp_x = rem.x + rem.width - sp_w;
                const tail = m.history[m.history.len - sp_w ..];
                var h_lo = clean(tail[0]);
                var h_hi = h_lo;
                for (tail) |hv| {
                    const cv = clean(hv);
                    h_lo = @min(h_lo, cv);
                    h_hi = @max(h_hi, cv);
                }
                const h_span = if (h_hi - h_lo > 1e-9) h_hi - h_lo else 1.0;
                for (tail, 0..) |hv, si| {
                    const norm = std.math.clamp((clean(hv) - h_lo) / h_span, 0, 0.999);
                    const lvl: usize = @intFromFloat(@floor(norm * 8.0));
                    _ = buf.setCell(sp_x + @as(u16, @intCast(si)), row_y, sparks[lvl], spark_st);
                }
                rem.width -= sp_w + 1;
            }

            // Bullet bar (`<= 10` cols).
            const bar_st = self.statusStyle(m);
            if (rem.width >= 18) {
                const bw: u16 = @min(@as(u16, 10), rem.width / 3);
                const bx = rem.x + rem.width - bw;
                const scale_hi = @max(1e-6, @max(@abs(clean(m.actual)), @abs(clean(m.target))) * 1.15);
                const fill_n: u16 = @intFromFloat(@round(std.math.clamp(@abs(clean(m.actual)) / scale_hi, 0, 1) * @as(f64, @floatFromInt(bw))));
                const tick_x: u16 = @intFromFloat(@round(std.math.clamp(@abs(clean(m.target)) / scale_hi, 0, 1) * @as(f64, @floatFromInt(bw - 1))));
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    if (bi == tick_x) {
                        _ = buf.setCell(bx + bi, row_y, "│", self.header_style.over(self.style));
                    } else if (bi < fill_n) {
                        _ = buf.setCell(bx + bi, row_y, "█", bar_st);
                    } else {
                        _ = buf.setCell(bx + bi, row_y, "░", track_st);
                    }
                }
                rem.width -= bw + 1;
            }

            // Right-aligned actual / target figures, left-aligned metric name.
            var abuf: [20]u8 = undefined;
            var tbuf: [20]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s}/{s}{s}",
                .{
                    format.compact(clean(m.actual), &abuf),
                    format.compact(clean(m.target), &tbuf),
                    m.unit,
                },
                bar_st,
                buf,
            );
            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, m.name, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "kpi scorecard renders actual vs target bullet bars and sparklines" {
    var ks: KpiScorecard = .{
        .title = "Bistro KPIs",
        .metrics = &.{
            .{ .name = "Covers", .actual = 142, .target = 130, .history = &.{ 110, 118, 125, 134, 142 } },
            .{ .name = "Food Cost", .actual = 27.4, .target = 28.0, .unit = "%", .higher_is_better = false, .history = &.{ 30, 29, 28.5, 28, 27.4 } },
            .{ .name = "Avg Check", .actual = 64, .target = 70, .unit = "$", .history = &.{ 60, 62, 61, 63, 64 } },
        },
    };
    try testing.expect(KpiScorecard.attainmentRatio(ks.metrics[0]) > 1.0);
    try testing.expect(ks.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ks.selected);
    try testing.expect(ks.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 46, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 46, 6));
    defer buf.deinit();
    ks.render(.init(0, 0, 46, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ks, "");
    try expectRender(testing.allocator, 1, 1, KpiScorecard{}, "N");
}
