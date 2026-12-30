//! `YieldCurve`: maturity-by-rate fixed-income term structure comparing
//! current, prior-month, and year-ago curves with curve-slope (`bps`) readout.

const canvas = @import("canvas.zig");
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

pub const YieldSnapshot = struct {
    name: []const u8,
    /// Annualized percentage yields (`%`) across `tenors`.
    rates: []const f64,
};

pub const YieldCurve = struct {
    title: []const u8 = "Yield Curve",
    tenors: []const []const u8 = &.{ "3M", "6M", "1Y", "2Y", "5Y", "10Y", "30Y" },
    curves: []const YieldSnapshot = &.{},
    selected_curve: usize = 0,
    selected_tenor: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No curve",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    prior_warning_style: Style = Style.default.withFg(.yellow),
    historical_muted_style: Style = Style.default.withDim(),
    inverted_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -100, 1000) else 0;
    }

    fn maxTenors(self: YieldCurve) usize {
        var m: usize = 0;
        for (self.curves) |c| m = @max(m, c.rates.len);
        return m;
    }

    /// Long-minus-short term spread in basis points (`100 bps = 1.00%`).
    pub fn slopeBps(self: YieldCurve, curve_idx: usize) f64 {
        if (curve_idx >= self.curves.len) return 0;
        const r = self.curves[curve_idx].rates;
        if (r.len < 2) return 0;
        return (clean(r[r.len - 1]) - clean(r[0])) * 100.0;
    }

    fn curveStyle(self: YieldCurve, idx: usize) Style {
        if (idx == 0 and self.slopeBps(0) < 0) {
            return self.inverted_danger_style.over(self.style);
        }
        return switch (idx % 3) {
            0 => self.current_accent_style.over(self.style),
            1 => self.prior_warning_style.over(self.style),
            else => self.historical_muted_style.over(self.style),
        };
    }

    pub fn handleKey(self: *YieldCurve, key: Key) bool {
        const cc = self.curves.len;
        const tc = self.maxTenors();
        if (!self.focused or cc == 0 or tc == 0) return false;
        const cur_c = @min(self.selected_curve, cc - 1);
        const cur_t = @min(self.selected_tenor, tc - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_tenor = cur_t -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_tenor = @min(cur_t + 1, tc - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_curve = cur_c -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_curve = @min(cur_c + 1, cc - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *YieldCurve, event: MouseEvent, area: Rect) bool {
        const cc = self.curves.len;
        const tc = self.maxTenors();
        if (cc == 0 or tc == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        self.selected_tenor = @min((@as(usize, event.col - area.x) * tc) / @as(usize, area.width), tc - 1);
        return true;
    }

    pub fn render(self: YieldCurve, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const cc = self.curves.len;
        const tc = self.maxTenors();
        if (cc == 0 or tc == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var y_lo: f64 = std.math.inf(f64);
        var y_hi: f64 = -std.math.inf(f64);
        for (self.curves) |cv| {
            for (cv.rates) |raw| {
                const v = clean(raw);
                y_lo = @min(y_lo, v);
                y_hi = @max(y_hi, v);
            }
        }
        if (!std.math.isFinite(y_lo)) {
            y_lo = 0;
            y_hi = 5;
        }
        const pad = @max(0.15, (y_hi - y_lo) * 0.12);
        y_lo -= pad;
        y_hi += pad;

        const sc = @min(self.selected_curve, cc - 1);
        const snap = self.curves[sc];
        const st_idx = if (snap.rates.len > 0) @min(self.selected_tenor, snap.rates.len - 1) else 0;
        const rate = if (snap.rates.len > 0) clean(snap.rates[st_idx]) else 0;
        const slope = self.slopeBps(sc);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [20]u8 = undefined;
            var sbuf: [20]u8 = undefined;
            var ttag_buf: [16]u8 = undefined;
            const ttag = if (st_idx < self.tenors.len)
                self.tenors[st_idx]
            else
                std.fmt.bufPrint(&ttag_buf, "T{d}", .{st_idx}) catch "T";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s}={s}% ({s}{s}bp)",
                .{
                    snap.name,
                    ttag,
                    format.compact(rate, &rbuf),
                    if (slope >= 0) "+" else "",
                    format.compact(slope, &sbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_footer = body.height >= 4 and self.tenors.len > 0;
        const plot_h: u16 = if (has_footer) body.height - 1 else body.height;
        const plot: Rect = .init(body.x, body.y, body.width, plot_h);

        const x_hi: f64 = if (tc > 1) @floatFromInt(tc - 1) else 1.0;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, x_hi };
        dots.y_bounds = .{ y_lo, y_hi };

        // Draw historical curves first so current curve sits on top.
        var ci_rev: usize = cc;
        while (ci_rev > 0) {
            ci_rev -= 1;
            const cv = self.curves[ci_rev];
            if (cv.rates.len == 0) continue;
            dots.style = self.curveStyle(ci_rev);
            var prev = clean(cv.rates[0]);
            dots.point(0, prev);
            for (cv.rates[1..], 1..) |raw, ti| {
                const cur = clean(raw);
                dots.line(@floatFromInt(ti - 1), prev, @floatFromInt(ti), cur);
                prev = cur;
            }
        }

        if (has_footer) {
            const lbl_st = self.label_style.over(self.style);
            const n_lbl = @min(tc, self.tenors.len);
            for (0..n_lbl) |ti| {
                const nx = if (tc <= 1) 0.0 else @as(f64, @floatFromInt(ti)) / x_hi;
                const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width -| 3))));
                rows.cut(.init(body.x + cx, body.y + plot_h, @min(@as(u16, 4), body.width - cx), 1), self.tenors[ti], lbl_st, buf);
            }
        }

        if (self.focused and snap.rates.len > 0) {
            const nx = std.math.clamp(@as(f64, @floatFromInt(st_idx)) / x_hi, 0, 1);
            const ny = std.math.clamp((rate - y_lo) / (y_hi - y_lo), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "yield curve compares term structures and computes basis-point slope" {
    var yc: YieldCurve = .{
        .title = "Agri Financing Curve",
        .tenors = &.{ "3M", "1Y", "2Y", "5Y", "10Y" },
        .curves = &.{
            .{ .name = "Now", .rates = &.{ 4.2, 4.35, 4.5, 4.75, 5.05 } },
            .{ .name = "-1Y", .rates = &.{ 5.1, 4.95, 4.7, 4.45, 4.30 } },
        },
    };
    try testing.expect(yc.slopeBps(0) > 0);
    try testing.expect(yc.slopeBps(1) < 0);
    try testing.expect(yc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), yc.selected_tenor);
    try testing.expect(yc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), yc.selected_curve);
    try testing.expect(yc.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 8));
    defer buf.deinit();
    yc.render(.init(0, 0, 42, 8), &buf);
    try expectRender(testing.allocator, 0, 0, yc, "");
    try expectRender(testing.allocator, 1, 1, YieldCurve{}, "N");
}
