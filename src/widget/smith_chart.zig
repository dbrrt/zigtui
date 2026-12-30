//! `SmithChart`: normalized RF impedance reflection grid (`Gamma = (z-1)/(z+1)`)
//! plotting load trajectories against constant-resistance and VSWR circles.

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

pub const ImpedancePoint = struct {
    /// Normalized resistance `R / Z0` (`>= 0`).
    r: f64,
    /// Normalized reactance `X / Z0`.
    x: f64,
    freq_mhz: f64 = 0,
};

pub const SmithChart = struct {
    title: []const u8 = "Smith Chart",
    points: []const ImpedancePoint = &.{},
    /// Target VSWR circle (`<= 1` disables the VSWR ring).
    vswr_circle: f64 = 2.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No impedance",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    trace_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    vswr_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanR(r: f64) f64 {
        return if (std.math.isFinite(r) and r >= 0) @min(r, 1e6) else 0;
    }

    fn cleanX(x: f64) f64 {
        return if (std.math.isFinite(x)) std.math.clamp(x, -1e6, 1e6) else 0;
    }

    pub fn gammaOf(pt: ImpedancePoint) [2]f64 {
        const r = cleanR(pt.r);
        const x = cleanX(pt.x);
        const den = (r + 1.0) * (r + 1.0) + x * x;
        if (den < 1e-12) return .{ 0, 0 };
        return .{
            (r * r + x * x - 1.0) / den,
            (2.0 * x) / den,
        };
    }

    pub fn vswrOf(pt: ImpedancePoint) f64 {
        const g = gammaOf(pt);
        const mag = @min(0.99, std.math.hypot(g[0], g[1]));
        return (1.0 + mag) / (1.0 - mag);
    }

    fn drawCircle(dots: *canvas.Canvas, cx: f64, cy: f64, rad: f64) void {
        const steps: usize = 32;
        var px = cx + rad;
        var py = cy;
        for (1..steps + 1) |i| {
            const a = (@as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps))) * std.math.tau;
            const nx = cx + rad * @cos(a);
            const ny = cy + rad * @sin(a);
            dots.line(px, py, nx, ny);
            px = nx;
            py = ny;
        }
    }

    pub fn handleKey(self: *SmithChart, key: Key) bool {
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

    pub fn handleMouse(self: *SmithChart, event: MouseEvent, area: Rect) bool {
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

    pub fn render(self: SmithChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [20]u8 = undefined;
            var xbuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            const xv = cleanX(sp.x);
            const sign: []const u8 = if (xv >= 0) "+" else "";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "z={s}{s}j{s} SWR={s}",
                .{
                    format.compact(cleanR(sp.r), &rbuf),
                    sign,
                    format.compact(xv, &xbuf),
                    format.compact(vswrOf(sp), &vbuf),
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
        const x_ext = 1.06 * (dw / sz);
        const y_ext = 1.06 * (dh / sz);

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -x_ext, x_ext };
        dots.y_bounds = .{ -y_ext, y_ext };

        // Smith chart grid: |Gamma|=1 boundary, r=1 circle, r=0.5 circle, real axis.
        dots.style = self.axis_style.over(self.style);
        drawCircle(&dots, 0, 0, 1.0);
        drawCircle(&dots, 0.5, 0, 0.5);
        drawCircle(&dots, 1.0 / 3.0, 0, 2.0 / 3.0);
        dots.line(-1.0, 0, 1.0, 0);

        // Constant VSWR circle.
        if (std.math.isFinite(self.vswr_circle) and self.vswr_circle > 1.01) {
            const swr = @min(self.vswr_circle, 100.0);
            const g_rad = (swr - 1.0) / (swr + 1.0);
            dots.style = self.vswr_warning_style.over(self.style);
            drawCircle(&dots, 0, 0, g_rad);
        }

        // Load impedance trajectory.
        dots.style = self.trace_accent_style.over(self.style);
        var prev_g = gammaOf(self.points[0]);
        dots.point(prev_g[0], prev_g[1]);
        for (self.points[1..]) |cur| {
            const cg = gammaOf(cur);
            dots.line(prev_g[0], prev_g[1], cg[0], cg[1]);
            prev_g = cg;
        }

        if (self.focused) {
            const sg = gammaOf(sp);
            const nx = std.math.clamp((sg[0] + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((sg[1] + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "smith chart projects normalized impedance onto reflection plane" {
    var sc: SmithChart = .{
        .title = "Induction Coil",
        .vswr_circle = 2.0,
        .points = &.{
            .{ .r = 0.5, .x = -0.8, .freq_mhz = 2400 },
            .{ .r = 0.8, .x = -0.3, .freq_mhz = 2425 },
            .{ .r = 1.05, .x = 0.05, .freq_mhz = 2450 },
            .{ .r = 1.4, .x = 0.6, .freq_mhz = 2475 },
        },
    };
    const matched = SmithChart.gammaOf(.{ .r = 1.0, .x = 0.0 });
    try testing.expectApproxEqAbs(@as(f64, 0.0), matched[0], 1e-6);
    try testing.expectApproxEqAbs(@as(f64, 0.0), matched[1], 1e-6);
    try testing.expect(sc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), sc.selected);
    try testing.expect(sc.handleMouse(.{ .col = 14, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    sc.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, sc, "");
    try expectRender(testing.allocator, 1, 1, SmithChart{}, "N");
}
