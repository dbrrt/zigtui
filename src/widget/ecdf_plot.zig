//! `EcdfPlot`: empirical cumulative distribution step curves (`0.0..1.0`)
//! comparing sample percentiles across one or more series.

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

pub const EcdfSeries = struct {
    name: []const u8,
    /// Sample observations ordered from smallest to largest.
    values: []const f64,
};

pub const EcdfPlot = struct {
    title: []const u8 = "ECDF",
    series: []const EcdfSeries = &.{},
    selected_series: usize = 0,
    /// Inspected percentile (`0..100`).
    percentile_pct: u8 = 50,
    show_header: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn quantileAt(vals: []const f64, pct: u8) f64 {
        if (vals.len == 0) return 0;
        const p = @min(pct, 100);
        const idx = (@as(usize, p) * (vals.len - 1)) / 100;
        return clean(vals[idx]);
    }

    pub fn handleKey(self: *EcdfPlot, key: Key) bool {
        if (!self.focused or self.series.len == 0) return false;
        const cur_p = @min(self.percentile_pct, 100);
        const cur_s = @min(self.selected_series, self.series.len - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.percentile_pct = cur_p -| 5;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.percentile_pct = @min(cur_p + 5, 100);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_series = if (cur_s == 0) self.series.len - 1 else cur_s - 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_series = (cur_s + 1) % self.series.len;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EcdfPlot, event: MouseEvent, area: Rect) bool {
        if (self.series.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_p = @min(self.percentile_pct, 100);
        if (event.action == .scroll_up) {
            self.percentile_pct = @min(cur_p + 5, 100);
            return true;
        }
        if (event.action == .scroll_down) {
            self.percentile_pct = cur_p -| 5;
            return true;
        }
        if (event.isLeft(.press) or event.action == .drag) {
            const hdr: u16 = @intFromBool(self.show_header and area.height > 1);
            const body = rows.below(area, hdr);
            if (!body.isEmpty() and body.contains(event.position())) {
                const rel_y = body.bottom() - 1 - event.row;
                const denom = @max(@as(u16, 1), body.height - 1);
                self.percentile_pct = @intCast(@min(100, (@as(u32, rel_y) * 100) / denom));
                return true;
            }
        }
        return false;
    }

    pub fn render(self: EcdfPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var any_vals = false;
        var lo: f64 = 1e9;
        var hi: f64 = -1e9;
        for (self.series) |s| {
            for (s.values) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
                any_vals = true;
            }
        }
        if (!any_vals) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }
        if (hi - lo < 1e-6) {
            lo -= 1;
            hi += 1;
        }

        const sel_s = @min(self.selected_series, self.series.len - 1);
        const pct = @min(self.percentile_pct, 100);
        const qv = quantileAt(self.series[sel_s].values, pct);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var qbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} p{d}={s}",
                .{ self.series[sel_s].name, pct, format.compact(qv, &qbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;
        const has_axes = body.width >= 8 and body.height >= 3;
        const plot: Rect = if (has_axes)
            .init(body.x + 4, body.y, body.width - 4, body.height - 1)
        else
            body;

        if (has_axes) {
            const ax_st = self.axis_style.over(self.style);
            rows.cut(.init(body.x, plot.y, 3, 1), "1.0", meta, buf);
            rows.cut(.init(body.x, plot.bottom() - 1, 3, 1), "0.0", meta, buf);
            var ry: u16 = plot.y;
            while (ry < plot.bottom()) : (ry += 1) {
                _ = buf.setCell(body.x + 3, ry, "│", ax_st);
            }
            var rx: u16 = plot.x;
            while (rx < plot.right()) : (rx += 1) {
                _ = buf.setCell(rx, body.bottom() - 1, "─", ax_st);
            }
            _ = buf.setCell(body.x + 3, body.bottom() - 1, "└", ax_st);
        }

        if (plot.isEmpty()) return;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ lo, hi };
        dots.y_bounds = .{ 0, 1 };

        // Horizontal percentile guide line.
        const p_unit = @as(f64, @floatFromInt(pct)) / 100.0;
        dots.style = self.axis_style.over(self.style);
        dots.line(lo, p_unit, hi, p_unit);

        for (self.series, 0..) |s, si| {
            if (s.values.len == 0) continue;
            dots.style = switch (si % 3) {
                0 => self.primary_accent_style.over(self.style),
                1 => self.secondary_success_style.over(self.style),
                else => self.tertiary_warning_style.over(self.style),
            };
            const n_f: f64 = @floatFromInt(s.values.len);
            var prev_x = lo;
            var prev_y: f64 = 0;
            for (s.values, 0..) |raw, i| {
                const vx = clean(raw);
                const vy = @as(f64, @floatFromInt(i + 1)) / n_f;
                dots.line(prev_x, prev_y, vx, prev_y);
                dots.line(vx, prev_y, vx, vy);
                prev_x = vx;
                prev_y = vy;
            }
            dots.line(prev_x, prev_y, hi, prev_y);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ecdf plot renders empirical step curves and percentile readout" {
    var ecdf: EcdfPlot = .{
        .title = "Ticket ECDF",
        .percentile_pct = 50,
        .series = &.{
            .{ .name = "Lunch", .values = &.{ 4, 5, 6, 7, 9, 12 } },
            .{ .name = "Dinner", .values = &.{ 6, 8, 9, 11, 14, 18 } },
        },
    };
    try testing.expect(ecdf.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(u8, 55), ecdf.percentile_pct);
    try testing.expect(ecdf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ecdf.selected_series);
    try testing.expect(ecdf.handleMouse(.{ .col = 10, .row = 1, .button = .left, .action = .press }, .init(0, 0, 32, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 6));
    defer buf.deinit();
    ecdf.render(.init(0, 0, 32, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ecdf, "");
    try expectRender(testing.allocator, 1, 1, EcdfPlot{}, "N");
}
