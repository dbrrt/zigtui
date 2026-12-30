//! `BodePlot`: dual stacked log-frequency Bode plots of magnitude (`dB`) and
//! phase (`deg`) with `0 dB` / `-180 deg` stability reference lines.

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

pub const BodePoint = struct {
    freq_hz: f64,
    mag_db: f64,
    phase_deg: f64,
};

pub const BodePlot = struct {
    title: []const u8 = "Bode Plot",
    points: []const BodePoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No response",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    mag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    phase_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    fn logFreq(hz: f64) f64 {
        const safe = if (std.math.isFinite(hz) and hz > 1e-6) @min(hz, 1e12) else 1.0;
        return @log10(safe);
    }

    pub fn handleKey(self: *BodePlot, key: Key) bool {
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

    pub fn handleMouse(self: *BodePlot, event: MouseEvent, area: Rect) bool {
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

    pub fn render(self: BodePlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lf_lo = logFreq(self.points[0].freq_hz);
        var lf_hi = lf_lo;
        var m_lo: f64 = 0;
        var m_hi: f64 = 0;
        var p_lo: f64 = -180;
        var p_hi: f64 = 0;
        for (self.points) |pt| {
            const lf = logFreq(pt.freq_hz);
            const m = clean(pt.mag_db);
            const p = clean(pt.phase_deg);
            lf_lo = @min(lf_lo, lf);
            lf_hi = @max(lf_hi, lf);
            m_lo = @min(m_lo, m);
            m_hi = @max(m_hi, m);
            p_lo = @min(p_lo, p);
            p_hi = @max(p_hi, p);
        }
        if (lf_hi - lf_lo < 1e-4) {
            lf_lo -= 0.5;
            lf_hi += 0.5;
        }
        if (m_hi - m_lo < 1.0) {
            m_lo -= 3;
            m_hi += 3;
        }
        if (p_hi - p_lo < 5.0) {
            p_lo -= 15;
            p_hi += 15;
        }

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var fbuf: [20]u8 = undefined;
            var mbuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}Hz {s}dB {s}deg",
                .{
                    format.compact(if (std.math.isFinite(sp.freq_hz) and sp.freq_hz > 0) sp.freq_hz else 1, &fbuf),
                    format.compact(clean(sp.mag_db), &mbuf),
                    format.compact(clean(sp.phase_deg), &pbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const mag_h: u16 = if (body.height >= 4) (body.height + 1) / 2 else body.height;
        const phase_h: u16 = body.height - mag_h;
        const mag_rect: Rect = .init(body.x, body.y, body.width, mag_h);

        // Magnitude pane.
        if (!mag_rect.isEmpty()) {
            var mdots = canvas.Canvas.init(buf, mag_rect);
            mdots.x_bounds = .{ lf_lo, lf_hi };
            mdots.y_bounds = .{ m_lo, m_hi };
            mdots.style = self.axis_style.over(self.style);
            mdots.line(lf_lo, 0, lf_hi, 0);

            mdots.style = self.mag_accent_style.over(self.style);
            var prev = self.points[0];
            mdots.point(logFreq(prev.freq_hz), clean(prev.mag_db));
            for (self.points[1..]) |cur| {
                mdots.line(logFreq(prev.freq_hz), clean(prev.mag_db), logFreq(cur.freq_hz), clean(cur.mag_db));
                prev = cur;
            }
            if (self.focused) {
                const nx = std.math.clamp((logFreq(sp.freq_hz) - lf_lo) / (lf_hi - lf_lo), 0, 1);
                const ny = std.math.clamp((clean(sp.mag_db) - m_lo) / (m_hi - m_lo), 0, 1);
                const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(mag_rect.width - 1))));
                const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(mag_rect.height - 1))));
                _ = buf.setCell(mag_rect.x + cx, mag_rect.y + cy, "◆", self.selected_style.over(self.style));
            }
        }

        // Phase pane.
        if (phase_h > 0) {
            const phase_rect: Rect = .init(body.x, body.y + mag_h, body.width, phase_h);
            var pdots = canvas.Canvas.init(buf, phase_rect);
            pdots.x_bounds = .{ lf_lo, lf_hi };
            pdots.y_bounds = .{ p_lo, p_hi };
            pdots.style = self.axis_style.over(self.style);
            pdots.line(lf_lo, -180, lf_hi, -180);

            pdots.style = self.phase_warning_style.over(self.style);
            var prev = self.points[0];
            pdots.point(logFreq(prev.freq_hz), clean(prev.phase_deg));
            for (self.points[1..]) |cur| {
                pdots.line(logFreq(prev.freq_hz), clean(prev.phase_deg), logFreq(cur.freq_hz), clean(cur.phase_deg));
                prev = cur;
            }
            if (self.focused) {
                const nx = std.math.clamp((logFreq(sp.freq_hz) - lf_lo) / (lf_hi - lf_lo), 0, 1);
                const ny = std.math.clamp((clean(sp.phase_deg) - p_lo) / (p_hi - p_lo), 0, 1);
                const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(phase_rect.width - 1))));
                const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(phase_rect.height - 1))));
                _ = buf.setCell(phase_rect.x + cx, phase_rect.y + cy, "◆", self.selected_style.over(self.style));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bode plot stacks log-frequency magnitude and phase curves" {
    var bp: BodePlot = .{
        .title = "PID Loop",
        .points = &.{
            .{ .freq_hz = 1, .mag_db = 20, .phase_deg = -15 },
            .{ .freq_hz = 10, .mag_db = 12, .phase_deg = -65 },
            .{ .freq_hz = 100, .mag_db = 0, .phase_deg = -135 },
            .{ .freq_hz = 1000, .mag_db = -18, .phase_deg = -195 },
        },
    };
    try testing.expect(bp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), bp.selected);
    try testing.expect(bp.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    bp.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, bp, "");
    try expectRender(testing.allocator, 1, 1, BodePlot{}, "N");
}
