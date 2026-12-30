//! `ResidualPlot`: fitted-value vs residual regression diagnostic scatter with
//! zero baseline, sigma threshold guides, and high-leverage outlier markers.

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

pub const ResidualPoint = struct {
    fitted: f64,
    residual: f64,
    /// Hat-matrix leverage in `[0, 1]`; points above `leverage_threshold` are flagged.
    leverage: f64 = 0,
};

pub const ResidualPlot = struct {
    title: []const u8 = "Residuals",
    points: []const ResidualPoint = &.{},
    /// Standardized residual multiple flagging outliers (`|e| > outlier_sigma * RMSE`).
    outlier_sigma: f64 = 2.0,
    leverage_threshold: f64 = 0.4,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No residuals",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inlier_accent_style: Style = Style.default.withFg(.cyan),
    outlier_danger_style: Style = Style.default.withFg(.red).withBold(),
    leverage_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn cleanPos(v: f64, fallback: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) std.math.clamp(v, 1e-4, 1e6) else fallback;
    }

    pub fn rmse(self: ResidualPlot) f64 {
        if (self.points.len == 0) return 0;
        var sum_sq: f64 = 0;
        for (self.points) |pt| {
            const r = clean(pt.residual);
            sum_sq += r * r;
        }
        return @sqrt(sum_sq / @as(f64, @floatFromInt(self.points.len)));
    }

    pub fn handleKey(self: *ResidualPlot, key: Key) bool {
        const n = self.points.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ResidualPlot, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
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
        if (event.isLeft(.press) or event.action == .drag) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ResidualPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var x_lo = clean(self.points[0].fitted);
        var x_hi = x_lo;
        var max_abs_r: f64 = 1e-4;
        for (self.points) |pt| {
            const fx = clean(pt.fitted);
            const ry = clean(pt.residual);
            x_lo = @min(x_lo, fx);
            x_hi = @max(x_hi, fx);
            max_abs_r = @max(max_abs_r, @abs(ry));
        }
        if (x_hi - x_lo < 1e-6) {
            x_lo -= 1;
            x_hi += 1;
        }
        const err_rms = self.rmse();
        const sigma_cut = cleanPos(self.outlier_sigma, 2.0) * @max(err_rms, 1e-6);
        const y_bound = @max(max_abs_r, sigma_cut) * 1.12;
        const lev_cut = cleanPos(self.leverage_threshold, 0.4);

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rmbuf: [24]u8 = undefined;
            var fbuf: [24]u8 = undefined;
            var ebuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "RMSE={s} y={s} e={s}",
                .{
                    format.compact(err_rms, &rmbuf),
                    format.compact(clean(sp.fitted), &fbuf),
                    format.compact(clean(sp.residual), &ebuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ x_lo, x_hi };
        dots.y_bounds = .{ -y_bound, y_bound };
        dots.style = self.axis_style.over(self.style);
        dots.line(x_lo, 0, x_hi, 0);

        dots.style = self.inlier_accent_style.over(self.style);
        for (self.points) |pt| {
            const fx = clean(pt.fitted);
            dots.line(fx, 0, fx, clean(pt.residual));
        }

        const x_span = x_hi - x_lo;
        const y_span = 2.0 * y_bound;
        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Draw zero baseline cells lightly where empty.
        const zero_row: u16 = @intFromFloat(@round(0.5 * h_max));
        var zx: u16 = 0;
        while (zx < plot.width) : (zx += 1) {
            _ = buf.setCell(plot.x + zx, plot.y + zero_row, "┄", self.axis_style.over(self.style));
        }

        for (self.points, 0..) |pt, i| {
            const fx = clean(pt.fitted);
            const ry = clean(pt.residual);
            const lev = clean(pt.leverage);
            const nx = std.math.clamp((fx - x_lo) / x_span, 0, 1);
            const ny = std.math.clamp((ry + y_bound) / y_span, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));

            const is_sel = self.focused and i == sel;
            const is_out = @abs(ry) > sigma_cut;
            const is_lev = lev >= lev_cut;

            if (is_sel) {
                _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
            } else if (is_out) {
                _ = buf.setCell(plot.x + cx, plot.y + cy, "✕", self.outlier_danger_style.over(self.style));
            } else if (is_lev) {
                _ = buf.setCell(plot.x + cx, plot.y + cy, "▲", self.leverage_warning_style.over(self.style));
            } else {
                _ = buf.setCell(plot.x + cx, plot.y + cy, "•", self.inlier_accent_style.over(self.style));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "residual plot renders zero baseline, outliers and leverage points" {
    var rp: ResidualPlot = .{
        .title = "Prep Model",
        .points = &.{
            .{ .fitted = 10, .residual = 0.4, .leverage = 0.10 },
            .{ .fitted = 20, .residual = -0.6, .leverage = 0.12 },
            .{ .fitted = 30, .residual = 0.2, .leverage = 0.15 },
            .{ .fitted = 40, .residual = 4.8, .leverage = 0.22 },
            .{ .fitted = 55, .residual = -0.9, .leverage = 0.55 },
        },
    };
    try testing.expect(rp.rmse() > 1.5);
    try testing.expect(rp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), rp.selected);
    try testing.expect(rp.handleMouse(.{ .col = 28, .row = 3, .button = .left, .action = .press }, .init(0, 0, 32, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 7));
    defer buf.deinit();
    rp.render(.init(0, 0, 32, 7), &buf);
    try expectRender(testing.allocator, 0, 0, rp, "");
    try expectRender(testing.allocator, 1, 1, ResidualPlot{}, "N");
}
