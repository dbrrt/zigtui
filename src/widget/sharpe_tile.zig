//! `SharpeTile`: risk-adjusted return summary card pairing `Sharpe`, `Sortino`,
//! `Calmar`, annualized return, annualized volatility, and equity sparkline.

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

pub const SharpeTile = struct {
    title: []const u8 = "Risk-Adjusted Return",
    sharpe: f64 = 0,
    sortino: f64 = 0,
    calmar: f64 = 0,
    annual_return_pct: f64 = 0,
    annual_vol_pct: f64 = 0,
    max_dd_pct: f64 = 0,
    equity_curve: []const f64 = &.{},
    selected_metric: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    spark_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const sparks = [_][]const u8{ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };
    const metric_labels = [_][]const u8{ "Sharpe", "Sortino", "Calmar", "CAGR", "AnnVol", "MaxDD" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    pub fn grade(sharpe_ratio: f64) []const u8 {
        const s = clean(sharpe_ratio);
        if (s >= 2.0) return "A+";
        if (s >= 1.5) return "A";
        if (s >= 1.0) return "B";
        if (s >= 0.5) return "C";
        return "D";
    }

    fn metricValue(self: SharpeTile, idx: usize) f64 {
        return switch (idx % 6) {
            0 => clean(self.sharpe),
            1 => clean(self.sortino),
            2 => clean(self.calmar),
            3 => clean(self.annual_return_pct),
            4 => clean(self.annual_vol_pct),
            else => clean(self.max_dd_pct),
        };
    }

    fn metricSuffix(idx: usize) []const u8 {
        return if (idx % 6 >= 3) "%" else "";
    }

    fn ratioStyle(self: SharpeTile, v: f64) Style {
        if (v >= 1.25) return self.good_success_style.over(self.style);
        if (v >= 0.6) return self.warn_warning_style.over(self.style);
        return self.bad_danger_style.over(self.style);
    }

    pub fn handleKey(self: *SharpeTile, key: Key) bool {
        if (!self.focused) return false;
        const cur: usize = @min(self.selected_metric, 5);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_metric = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_metric = @min(cur + 1, 5);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_metric = if (cur >= 3) cur - 3 else cur;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_metric = if (cur < 3) cur + 3 else cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SharpeTile, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected_metric, 5);
        if (event.action == .scroll_up) {
            self.selected_metric = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_metric = @min(cur + 1, 5);
            return true;
        }
        if (event.isLeft(.press)) {
            const col_idx: usize = if (area.width >= 3)
                @min(@as(usize, (event.col - area.x) * 3 / area.width), 2)
            else
                0;
            const has_hdr = self.show_header and area.height > 1;
            const rel_r = event.row -| (area.y + @as(u16, @intFromBool(has_hdr)));
            const row_band: usize = if (rel_r >= 1) 1 else 0;
            self.selected_metric = @min(row_band * 3 + col_idx, 5);
            return true;
        }
        return false;
    }

    pub fn render(self: SharpeTile, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const sel = @min(self.selected_metric, 5);
        const gr = grade(self.sharpe);
        const sh_st = self.ratioStyle(clean(self.sharpe));

        if (area.height == 1) {
            var vbuf: [16]u8 = undefined;
            var line: [48]u8 = undefined;
            const mark: []const u8 = if (self.focused) "◆" else "";
            const txt = std.fmt.bufPrint(
                &line,
                "{s}{s} [{s}] {s}:{s}{s}",
                .{
                    mark,
                    self.title,
                    gr,
                    metric_labels[sel],
                    format.compact(self.metricValue(sel), &vbuf),
                    metricSuffix(sel),
                },
            ) catch self.title;
            rows.cut(rows.rowRect(area, 0), txt, sh_st, buf);
            return;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            const focus_tag: []const u8 = if (self.focused) "◆" else "";
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}[{s}] {s}:{s}{s}",
                .{
                    focus_tag,
                    gr,
                    metric_labels[sel],
                    format.compact(self.metricValue(sel), &vbuf),
                    metricSuffix(sel),
                },
                sh_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Up to 2 rows of 3-column metrics (`Sharpe / Sortino / Calmar`, `CAGR / AnnVol / MaxDD`).
        const col_w: u16 = @max(@as(u16, 1), body.width / 3);
        const grid_rows: u16 = @min(@as(u16, 2), body.height);
        var gr_r: u16 = 0;
        while (gr_r < grid_rows) : (gr_r += 1) {
            const y = body.y + gr_r;
            var c: usize = 0;
            while (c < 3) : (c += 1) {
                const cx = body.x + @as(u16, @intCast(c)) * col_w;
                if (cx >= body.right()) break;
                const cw = @min(col_w, body.right() - cx);
                const m_idx = @as(usize, gr_r) * 3 + c;
                const val = self.metricValue(m_idx);
                const is_sel = (m_idx == sel) and self.focused;
                var vbuf: [16]u8 = undefined;
                var cell_buf: [32]u8 = undefined;
                const mark: []const u8 = if (is_sel) "◆" else " ";
                const sign: []const u8 = if (m_idx == 3 and val > 0) "+" else "";
                const txt = std.fmt.bufPrint(
                    &cell_buf,
                    "{s}{s}:{s}{s}{s}",
                    .{
                        mark,
                        metric_labels[m_idx],
                        sign,
                        format.compact(val, &vbuf),
                        metricSuffix(m_idx),
                    },
                ) catch "";
                const st = if (is_sel)
                    self.selected_style.over(self.style)
                else if (m_idx < 3)
                    self.ratioStyle(val)
                else if (m_idx == 5 and val < -15.0)
                    self.bad_danger_style.over(self.style)
                else
                    self.label_style.over(self.style);
                rows.cut(.init(cx, y, cw, 1), txt, st, buf);
            }
        }

        // Remaining rows: Sharpe quality gauge + equity sparkline.
        if (body.height > grid_rows) {
            const sy = body.y + body.height - 1;
            const spark_st = self.spark_accent_style.over(self.style);
            const trk_st = self.track_style.over(self.style);

            if (body.height >= grid_rows + 2 and body.width >= 10) {
                const gy = body.y + grid_rows;
                const lbl_x = buf.setString(body.x, gy, "Score ", @min(@as(u16, 6), body.width), meta);
                const gw = body.right() -| lbl_x;
                const ratio_norm = std.math.clamp(clean(self.sharpe) / 3.0, 0, 1);
                const fill_n: u16 = @intFromFloat(@round(ratio_norm * @as(f64, @floatFromInt(gw))));
                var gx: u16 = 0;
                while (gx < gw) : (gx += 1) {
                    _ = buf.setCell(lbl_x + gx, gy, if (gx < fill_n) "█" else "░", if (gx < fill_n) sh_st else trk_st);
                }
            }

            if (self.equity_curve.len > 0 and body.width >= 6) {
                const lbl_x = buf.setString(body.x, sy, "NAV ", @min(@as(u16, 4), body.width), meta);
                const sw = body.right() -| lbl_x;
                if (sw > 0) {
                    var lo = clean(self.equity_curve[0]);
                    var hi = lo;
                    for (self.equity_curve) |ev| {
                        const cv = clean(ev);
                        lo = @min(lo, cv);
                        hi = @max(hi, cv);
                    }
                    const span = if (hi - lo > 1e-9) hi - lo else 1.0;
                    var sx: u16 = 0;
                    while (sx < sw) : (sx += 1) {
                        const idx = (@as(usize, sx) * self.equity_curve.len) / @as(usize, sw);
                        const norm = std.math.clamp((clean(self.equity_curve[idx]) - lo) / span, 0, 0.999);
                        const lvl: usize = @intFromFloat(@floor(norm * 8.0));
                        _ = buf.setCell(lbl_x + sx, sy, sparks[lvl], spark_st);
                    }
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sharpe tile renders risk adjusted ratios grade and equity sparkline" {
    var st: SharpeTile = .{
        .title = "Pantry Alpha Fund",
        .sharpe = 1.84,
        .sortino = 2.46,
        .calmar = 1.62,
        .annual_return_pct = 17.8,
        .annual_vol_pct = 9.4,
        .max_dd_pct = -11.0,
        .equity_curve = &.{ 100, 103, 102, 106, 109, 107, 112, 116, 115, 119, 123 },
    };
    try testing.expectEqualStrings("A", SharpeTile.grade(st.sharpe));
    try testing.expect(st.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), st.selected_metric);
    try testing.expect(st.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 4), st.selected_metric);
    try testing.expect(st.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 46, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 46, 6));
    defer buf.deinit();
    st.render(.init(0, 0, 46, 6), &buf);
    try expectRender(testing.allocator, 0, 0, st, "");
    var b1 = try Buffer.init(testing.allocator, .init(0, 0, 1, 1));
    defer b1.deinit();
    st.render(.init(0, 0, 1, 1), &b1);
}
