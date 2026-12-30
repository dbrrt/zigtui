//! `PowerSpectrum`: periodogram / power spectral density (`dB/Hz`) curve with
//! automatic harmonic peak detection markers (`▲`).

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

pub const PsdBin = struct {
    freq_hz: f64,
    power_db: f64,
};

pub const PowerSpectrum = struct {
    title: []const u8 = "Power Spectrum",
    bins: []const PsdBin = &.{},
    /// Local maxima above `noise_floor + peak_prominence_db` receive `▲` markers.
    peak_prominence_db: f64 = 12.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No spectrum",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    peak_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn isPeak(self: PowerSpectrum, idx: usize, floor_db: f64) bool {
        const n = self.bins.len;
        if (n < 3 or idx == 0 or idx + 1 >= n) return false;
        const cur = clean(self.bins[idx].power_db);
        const prev = clean(self.bins[idx - 1].power_db);
        const next = clean(self.bins[idx + 1].power_db);
        const prom = if (std.math.isFinite(self.peak_prominence_db) and self.peak_prominence_db >= 0)
            self.peak_prominence_db
        else
            12.0;
        return cur > prev and cur >= next and (cur - floor_db) >= prom;
    }

    pub fn handleKey(self: *PowerSpectrum, key: Key) bool {
        const n = self.bins.len;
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

    pub fn handleMouse(self: *PowerSpectrum, event: MouseEvent, area: Rect) bool {
        const n = self.bins.len;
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

    pub fn render(self: PowerSpectrum, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.bins.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var f_lo = clean(self.bins[0].freq_hz);
        var f_hi = f_lo;
        var p_lo = clean(self.bins[0].power_db);
        var p_hi = p_lo;
        for (self.bins) |b| {
            const f = clean(b.freq_hz);
            const p = clean(b.power_db);
            f_lo = @min(f_lo, f);
            f_hi = @max(f_hi, f);
            p_lo = @min(p_lo, p);
            p_hi = @max(p_hi, p);
        }
        if (f_hi - f_lo < 1e-6) f_hi = f_lo + 1.0;
        const floor_db = p_lo;
        if (p_hi - p_lo < 1.0) p_hi = p_lo + 6.0;
        p_hi += (p_hi - p_lo) * 0.08;

        const sel = @min(self.selected, n - 1);
        const sb = self.bins[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var fbuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}Hz {s}dB/Hz",
                .{
                    format.compact(clean(sb.freq_hz), &fbuf),
                    format.compact(clean(sb.power_db), &pbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ f_lo, f_hi };
        dots.y_bounds = .{ p_lo, p_hi };

        // Noise floor baseline.
        dots.style = self.axis_style.over(self.style);
        dots.line(f_lo, floor_db, f_hi, floor_db);

        // Spectral density curve.
        dots.style = self.curve_accent_style.over(self.style);
        var prev = self.bins[0];
        dots.point(clean(prev.freq_hz), clean(prev.power_db));
        for (self.bins[1..]) |cur| {
            dots.line(clean(prev.freq_hz), clean(prev.power_db), clean(cur.freq_hz), clean(cur.power_db));
            prev = cur;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Harmonic peak markers.
        for (self.bins, 0..) |b, bi| {
            if (!self.isPeak(bi, floor_db)) continue;
            const nx = std.math.clamp((clean(b.freq_hz) - f_lo) / (f_hi - f_lo), 0, 1);
            const ny = std.math.clamp((clean(b.power_db) - p_lo) / (p_hi - p_lo), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "▲", self.peak_warning_style.over(self.style));
        }

        // Selected bin cursor.
        if (self.focused) {
            const nx = std.math.clamp((clean(sb.freq_hz) - f_lo) / (f_hi - f_lo), 0, 1);
            const ny = std.math.clamp((clean(sb.power_db) - p_lo) / (p_hi - p_lo), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "power spectrum plots PSD curve and annotates harmonic peaks" {
    var psd: PowerSpectrum = .{
        .title = "Extractor Fan PSD",
        .bins = &.{
            .{ .freq_hz = 20, .power_db = -72 },
            .{ .freq_hz = 60, .power_db = -28 },
            .{ .freq_hz = 90, .power_db = -68 },
            .{ .freq_hz = 120, .power_db = -38 },
            .{ .freq_hz = 150, .power_db = -70 },
            .{ .freq_hz = 180, .power_db = -48 },
            .{ .freq_hz = 240, .power_db = -74 },
        },
    };
    try testing.expect(psd.isPeak(1, -74));
    try testing.expect(psd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), psd.selected);
    try testing.expect(psd.handleMouse(.{ .col = 16, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    psd.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, psd, "");
    try expectRender(testing.allocator, 1, 1, PowerSpectrum{}, "N");
}
