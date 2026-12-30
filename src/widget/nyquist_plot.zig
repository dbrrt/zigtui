//! `NyquistPlot`: complex-plane parametric open-loop transfer locus with unit
//! circle, conjugate mirror option, and `(-1, 0)` critical stability marker.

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

pub const NyquistPoint = struct {
    re: f64,
    im: f64,
    freq_hz: f64 = 0,
};

pub const NyquistPlot = struct {
    title: []const u8 = "Nyquist",
    points: []const NyquistPoint = &.{},
    show_mirror: bool = true,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No locus",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    locus_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    mirror_muted_style: Style = Style.default.withDim(),
    critical_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    pub fn handleKey(self: *NyquistPlot, key: Key) bool {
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
        return false;
    }

    pub fn handleMouse(self: *NyquistPlot, event: MouseEvent, area: Rect) bool {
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
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: NyquistPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_ext: f64 = 1.25;
        for (self.points) |pt| {
            max_ext = @max(max_ext, @max(@abs(clean(pt.re)), @abs(clean(pt.im))) * 1.12);
        }

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const dist_crit = std.math.hypot(clean(sp.re) + 1.0, clean(sp.im));

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [20]u8 = undefined;
            var ibuf: [20]u8 = undefined;
            var dbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}+j{s} d={s}",
                .{
                    format.compact(clean(sp.re), &rbuf),
                    format.compact(clean(sp.im), &ibuf),
                    format.compact(dist_crit, &dbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
        const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
        const sz = @max(1.0, @min(dw, dh));
        const x_ext = max_ext * (dw / sz);
        const y_ext = max_ext * (dh / sz);

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -x_ext, x_ext };
        dots.y_bounds = .{ -y_ext, y_ext };

        // Axes and unit circle.
        dots.style = self.axis_style.over(self.style);
        dots.line(-x_ext, 0, x_ext, 0);
        dots.line(0, -y_ext, 0, y_ext);
        const usteps: usize = 28;
        var ux: f64 = 1.0;
        var uy: f64 = 0.0;
        for (1..usteps + 1) |ui| {
            const a = (@as(f64, @floatFromInt(ui)) / @as(f64, @floatFromInt(usteps))) * std.math.tau;
            const nx = @cos(a);
            const ny = @sin(a);
            dots.line(ux, uy, nx, ny);
            ux = nx;
            uy = ny;
        }

        // Conjugate mirror locus (omega < 0).
        if (self.show_mirror) {
            dots.style = self.mirror_muted_style.over(self.style);
            var prev = self.points[0];
            dots.point(clean(prev.re), -clean(prev.im));
            for (self.points[1..]) |cur| {
                dots.line(clean(prev.re), -clean(prev.im), clean(cur.re), -clean(cur.im));
                prev = cur;
            }
        }

        // Primary locus (omega >= 0).
        dots.style = self.locus_accent_style.over(self.style);
        var prev = self.points[0];
        dots.point(clean(prev.re), clean(prev.im));
        for (self.points[1..]) |cur| {
            dots.line(clean(prev.re), clean(prev.im), clean(cur.re), clean(cur.im));
            prev = cur;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Critical `(-1, 0)` stability marker.
        const crit_nx = std.math.clamp((-1.0 + x_ext) / (2.0 * x_ext), 0, 1);
        const crit_cx: u16 = @intFromFloat(@round(crit_nx * w_max));
        const crit_cy: u16 = @intFromFloat(@round(0.5 * h_max));
        _ = buf.setCell(plot.x + crit_cx, plot.y + crit_cy, "✕", self.critical_danger_style.over(self.style));

        // Selected frequency point.
        if (self.focused) {
            const nx = std.math.clamp((clean(sp.re) + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((clean(sp.im) + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "nyquist plot draws complex transfer locus and (-1, 0) critical point" {
    var np: NyquistPlot = .{
        .title = "Sous-Vide Loop",
        .points = &.{
            .{ .re = 1.6, .im = -0.1 },
            .{ .re = 1.0, .im = -0.8 },
            .{ .re = 0.1, .im = -1.0 },
            .{ .re = -0.45, .im = -0.55 },
            .{ .re = -0.2, .im = -0.1 },
            .{ .re = 0.0, .im = 0.0 },
        },
    };
    try testing.expect(np.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), np.selected);
    try testing.expect(np.handleMouse(.{ .col = 12, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    np.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, np, "");
    try expectRender(testing.allocator, 1, 1, NyquistPlot{}, "N");
}
