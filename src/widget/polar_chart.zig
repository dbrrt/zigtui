//! `PolarChart`: angle-by-radius series plotted over concentric Braille rings
//! and cardinal degree spokes.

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

pub const PolarPoint = struct {
    angle_deg: f64,
    radius: f64,
};

pub const PolarSeries = struct {
    name: []const u8,
    points: []const PolarPoint,
    closed: bool = true,
};

pub const PolarChart = struct {
    title: []const u8 = "Polar",
    series: []const PolarSeries = &.{},
    selected_series: usize = 0,
    selected_point: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No polar data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanAngle(deg: f64) f64 {
        if (!std.math.isFinite(deg)) return 0;
        const m = @mod(std.math.clamp(deg, -3.6e6, 3.6e6), 360.0);
        return if (m < 0) m + 360.0 else m;
    }

    fn cleanRadius(r: f64) f64 {
        return if (std.math.isFinite(r) and r > 0) @min(r, 1e9) else 0;
    }

    fn drawCircle(dots: *canvas.Canvas, rad: f64) void {
        const steps: usize = 32;
        var px = rad;
        var py: f64 = 0;
        for (1..steps + 1) |i| {
            const a = (@as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps))) * std.math.tau;
            const nx = rad * @cos(a);
            const ny = rad * @sin(a);
            dots.line(px, py, nx, ny);
            px = nx;
            py = ny;
        }
    }

    pub fn handleKey(self: *PolarChart, key: Key) bool {
        if (!self.focused or self.series.len == 0) return false;
        const cs = @min(self.selected_series, self.series.len - 1);
        const pts = self.series[cs].points;
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_series = if (cs == 0) self.series.len - 1 else cs - 1;
            self.selected_point = 0;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_series = (cs + 1) % self.series.len;
            self.selected_point = 0;
            return true;
        }
        if (pts.len == 0) return false;
        const cp = @min(self.selected_point, pts.len - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_point = if (cp == 0) pts.len - 1 else cp - 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_point = (cp + 1) % pts.len;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PolarChart, event: MouseEvent, area: Rect) bool {
        if (self.series.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cs = @min(self.selected_series, self.series.len - 1);
        const pts = self.series[cs].points;
        if (pts.len == 0) return false;
        const cp = @min(self.selected_point, pts.len - 1);
        if (event.action == .scroll_up) {
            self.selected_point = if (cp == 0) pts.len - 1 else cp - 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_point = (cp + 1) % pts.len;
            return true;
        }
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected_point = @min((rel * pts.len) / @as(usize, area.width), pts.len - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: PolarChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var max_r: f64 = 0;
        var any = false;
        for (self.series) |s| {
            for (s.points) |pt| {
                max_r = @max(max_r, cleanRadius(pt.radius));
                any = true;
            }
        }
        if (!any) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }
        if (!(max_r > 0)) max_r = 1.0;

        const sel_s = @min(self.selected_series, self.series.len - 1);
        const active_s = self.series[sel_s];
        const sel_p = if (active_s.points.len > 0) @min(self.selected_point, active_s.points.len - 1) else 0;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (active_s.points.len > 0) {
                const sp = active_s.points[sel_p];
                var abuf: [24]u8 = undefined;
                var rbuf: [24]u8 = undefined;
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{s} {s}deg r={s}",
                    .{
                        active_s.name,
                        format.compact(cleanAngle(sp.angle_deg), &abuf),
                        format.compact(cleanRadius(sp.radius), &rbuf),
                    },
                    meta,
                    buf,
                );
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
        const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
        const sz = @max(1.0, @min(dw, dh));
        const x_ext = dw / sz;
        const y_ext = dh / sz;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -x_ext, x_ext };
        dots.y_bounds = .{ -y_ext, y_ext };

        // Concentric rings and cardinal spokes.
        dots.style = self.axis_style.over(self.style);
        drawCircle(&dots, 0.48);
        drawCircle(&dots, 0.94);
        dots.line(-0.96, 0, 0.96, 0);
        dots.line(0, -0.96, 0, 0.96);

        for (self.series, 0..) |s, si| {
            if (s.points.len == 0) continue;
            dots.style = switch (si % 3) {
                0 => self.primary_accent_style.over(self.style),
                1 => self.secondary_success_style.over(self.style),
                else => self.tertiary_warning_style.over(self.style),
            };
            var first_xy: [2]f64 = .{ 0, 0 };
            var prev_xy: [2]f64 = .{ 0, 0 };
            for (s.points, 0..) |pt, pi| {
                const rad = (cleanRadius(pt.radius) / max_r) * 0.94;
                const theta = cleanAngle(pt.angle_deg) * (std.math.pi / 180.0);
                const xy: [2]f64 = .{ rad * @cos(theta), rad * @sin(theta) };
                if (pi == 0) {
                    first_xy = xy;
                    dots.point(xy[0], xy[1]);
                } else {
                    dots.line(prev_xy[0], prev_xy[1], xy[0], xy[1]);
                }
                prev_xy = xy;
            }
            if (s.closed and s.points.len > 2) {
                dots.line(prev_xy[0], prev_xy[1], first_xy[0], first_xy[1]);
            }
        }

        // Highlight active point.
        if (self.focused and active_s.points.len > 0) {
            const sp = active_s.points[sel_p];
            const rad = (cleanRadius(sp.radius) / max_r) * 0.94;
            const theta = cleanAngle(sp.angle_deg) * (std.math.pi / 180.0);
            const px = rad * @cos(theta);
            const py = rad * @sin(theta);
            const nx = std.math.clamp((px + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((py + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "polar chart renders concentric rings and polar angle-by-radius locus" {
    var pc: PolarChart = .{
        .title = "Oven Heat Ring",
        .series = &.{
            .{
                .name = "Deck",
                .points = &.{
                    .{ .angle_deg = 0, .radius = 240 },
                    .{ .angle_deg = 90, .radius = 255 },
                    .{ .angle_deg = 180, .radius = 230 },
                    .{ .angle_deg = 270, .radius = 245 },
                },
            },
        },
    };
    try testing.expect(pc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), pc.selected_point);
    try testing.expect(pc.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    pc.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, pc, "");
    try expectRender(testing.allocator, 1, 1, PolarChart{}, "N");
}
