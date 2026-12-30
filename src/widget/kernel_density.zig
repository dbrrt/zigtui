//! `KernelDensity`: smoothed continuous Gaussian kernel-density curves overlaid
//! across one or more sample distributions with a movable probe cursor.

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

pub const KdeSeries = struct {
    name: []const u8,
    samples: []const f64,
    /// `0` auto-selects a rule-of-thumb Gaussian bandwidth.
    bandwidth: f64 = 0,
};

pub const KernelDensity = struct {
    title: []const u8 = "KDE",
    series: []const KdeSeries = &.{},
    selected_series: usize = 0,
    /// Normalized cursor position in `[0.0, 1.0]` across the domain.
    cursor_ratio: f64 = 0.5,
    show_header: bool = true,
    empty_text: []const u8 = "No samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e8, 1e8) else 0;
    }

    fn cleanUnit(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0.5;
    }

    fn bandwidthFor(s: KdeSeries, domain_span: f64) f64 {
        if (std.math.isFinite(s.bandwidth) and s.bandwidth > 1e-6) return @min(s.bandwidth, 1e8);
        return @max(1e-4, domain_span * 0.14);
    }

    fn evalDensity(s: KdeSeries, x: f64, bw: f64) f64 {
        if (s.samples.len == 0) return 0;
        const limit = @min(s.samples.len, 256);
        const inv_sqrt_2pi = 0.3989422804014327;
        var acc: f64 = 0;
        for (s.samples[0..limit]) |raw| {
            const u = (x - clean(raw)) / bw;
            if (@abs(u) < 6.0) acc += @exp(-0.5 * u * u);
        }
        return (acc * inv_sqrt_2pi) / (@as(f64, @floatFromInt(limit)) * bw);
    }

    pub fn handleKey(self: *KernelDensity, key: Key) bool {
        if (!self.focused or self.series.len == 0) return false;
        const cur = cleanUnit(self.cursor_ratio);
        const cs = @min(self.selected_series, self.series.len - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.cursor_ratio = @max(0, cur - 0.05);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.cursor_ratio = @min(1, cur + 0.05);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_series = if (cs == 0) self.series.len - 1 else cs - 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_series = (cs + 1) % self.series.len;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KernelDensity, event: MouseEvent, area: Rect) bool {
        if (self.series.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = cleanUnit(self.cursor_ratio);
        if (event.action == .scroll_up) {
            self.cursor_ratio = @max(0, cur - 0.05);
            return true;
        }
        if (event.action == .scroll_down) {
            self.cursor_ratio = @min(1, cur + 0.05);
            return true;
        }
        if (event.isLeft(.press) or event.action == .drag) {
            const denom: f64 = @floatFromInt(@max(@as(u16, 1), area.width - 1));
            self.cursor_ratio = std.math.clamp(@as(f64, @floatFromInt(event.col - area.x)) / denom, 0, 1);
            return true;
        }
        return false;
    }

    pub fn render(self: KernelDensity, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var any_samples = false;
        var lo: f64 = 1e8;
        var hi: f64 = -1e8;
        for (self.series) |s| {
            for (s.samples[0..@min(s.samples.len, 256)]) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
                any_samples = true;
            }
        }
        if (!any_samples) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }
        const raw_span = if (hi - lo > 1e-4) hi - lo else 2.0;
        lo -= raw_span * 0.15;
        hi += raw_span * 0.15;
        const span = hi - lo;

        const grid_n: usize = 32;
        var max_d: f64 = 1e-9;
        for (self.series) |s| {
            if (s.samples.len == 0) continue;
            const bw = bandwidthFor(s, span);
            for (0..grid_n) |gi| {
                const x = lo + (@as(f64, @floatFromInt(gi)) / @as(f64, @floatFromInt(grid_n - 1))) * span;
                max_d = @max(max_d, evalDensity(s, x, bw));
            }
        }

        const sel_s = @min(self.selected_series, self.series.len - 1);
        const cr = cleanUnit(self.cursor_ratio);
        const cx_val = lo + cr * span;
        const cur_bw = bandwidthFor(self.series[sel_s], span);
        const cur_d = evalDensity(self.series[sel_s], cx_val, cur_bw);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var xbuf: [24]u8 = undefined;
            var dbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} x={s} f={s}",
                .{ self.series[sel_s].name, format.compact(cx_val, &xbuf), format.compact(cur_d, &dbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ lo, hi };
        dots.y_bounds = .{ 0, max_d * 1.05 };

        if (self.focused) {
            dots.style = self.axis_style.over(self.style);
            dots.line(cx_val, 0, cx_val, max_d * 1.05);
        }

        for (self.series, 0..) |s, si| {
            if (s.samples.len == 0) continue;
            dots.style = switch (si % 3) {
                0 => self.primary_accent_style.over(self.style),
                1 => self.secondary_success_style.over(self.style),
                else => self.tertiary_warning_style.over(self.style),
            };
            const bw = bandwidthFor(s, span);
            var px = lo;
            var py = evalDensity(s, lo, bw);
            for (1..grid_n) |gi| {
                const nx = lo + (@as(f64, @floatFromInt(gi)) / @as(f64, @floatFromInt(grid_n - 1))) * span;
                const ny = evalDensity(s, nx, bw);
                dots.line(px, py, nx, ny);
                px = nx;
                py = ny;
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "kernel density evaluates smoothed curves and scrubs probe cursor" {
    var kde: KernelDensity = .{
        .title = "Check Size KDE",
        .series = &.{
            .{ .name = "Weekday", .samples = &.{ 22, 24, 25, 27, 28, 30, 34 } },
            .{ .name = "Weekend", .samples = &.{ 34, 38, 40, 42, 45, 48, 54 } },
        },
    };
    try testing.expect(kde.handleKey(.{ .code = .right }));
    try testing.expectApproxEqAbs(@as(f64, 0.55), kde.cursor_ratio, 0.001);
    try testing.expect(kde.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), kde.selected_series);
    try testing.expect(kde.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 32, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 6));
    defer buf.deinit();
    kde.render(.init(0, 0, 32, 6), &buf);
    try expectRender(testing.allocator, 0, 0, kde, "");
    try expectRender(testing.allocator, 1, 1, KernelDensity{}, "N");
}
