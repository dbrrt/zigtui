//! `Spectrogram`: scrolling time-by-frequency acoustic/RF intensity waterfall
//! shaded across a thermal color ramp with a 2D frequency-time cursor.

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

pub const Spectrogram = struct {
    title: []const u8 = "Spectrogram",
    /// Time slices (`frames[t][bin]`, bin `0` = lowest frequency).
    frames: []const []const f64 = &.{},
    max_freq_hz: f64 = 4000,
    selected_frame: usize = 0,
    selected_bin: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No spectrum",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    floor_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const shades = [_][]const u8{ "·", "░", "▒", "▓", "█" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn cleanFreq(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e12) else 1000;
    }

    fn maxBins(self: Spectrogram) usize {
        var m: usize = 0;
        for (self.frames) |fr| m = @max(m, fr.len);
        return m;
    }

    fn sampleAt(self: Spectrogram, fi: usize, bi: usize) f64 {
        if (fi >= self.frames.len) return 0;
        const fr = self.frames[fi];
        if (bi >= fr.len) return 0;
        return clean(fr[bi]);
    }

    pub fn handleKey(self: *Spectrogram, key: Key) bool {
        const fc = self.frames.len;
        const bc = self.maxBins();
        if (!self.focused or fc == 0 or bc == 0) return false;
        const cf = @min(self.selected_frame, fc - 1);
        const cb = @min(self.selected_bin, bc - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_frame = cf -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_frame = @min(cf + 1, fc - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_bin = @min(cb + 1, bc - 1);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_bin = cb -| 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *Spectrogram, event: MouseEvent, area: Rect) bool {
        const fc = self.frames.len;
        const bc = self.maxBins();
        if (fc == 0 or bc == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const has_hdr = self.show_header and area.height > 1;
        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty() or !plot.contains(event.position())) return false;

        self.selected_frame = @min((@as(usize, event.col - plot.x) * fc) / @as(usize, plot.width), fc - 1);
        const inv_row: usize = (plot.height - 1) - (event.row - plot.y);
        self.selected_bin = @min((inv_row * bc) / @as(usize, plot.height), bc - 1);
        return true;
    }

    pub fn render(self: Spectrogram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const fc = self.frames.len;
        const bc = self.maxBins();
        if (fc == 0 or bc == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo: f64 = self.sampleAt(0, 0);
        var hi: f64 = lo;
        for (self.frames) |fr| {
            for (fr) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        const span = if (hi - lo > 1e-6) hi - lo else 1.0;

        const sf = @min(self.selected_frame, fc - 1);
        const sb = @min(self.selected_bin, bc - 1);
        const bin_hz = if (bc <= 1)
            cleanFreq(self.max_freq_hz)
        else
            (@as(f64, @floatFromInt(sb)) / @as(f64, @floatFromInt(bc - 1))) * cleanFreq(self.max_freq_hz);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hbuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "t={d} {s}Hz {s}dB",
                .{
                    sf,
                    format.compact(bin_hz, &hbuf),
                    format.compact(self.sampleAt(sf, sb), &vbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var ry: u16 = 0;
        while (ry < plot.height) : (ry += 1) {
            const inv_y: usize = (plot.height - 1) - ry;
            const bi = @min((inv_y * bc) / @as(usize, plot.height), bc - 1);
            var cx: u16 = 0;
            while (cx < plot.width) : (cx += 1) {
                const fi = @min((@as(usize, cx) * fc) / @as(usize, plot.width), fc - 1);
                const val = self.sampleAt(fi, bi);
                const norm = std.math.clamp((val - lo) / span, 0, 0.999);
                const lvl: usize = @intFromFloat(@floor(norm * 5.0));
                const st = switch (lvl) {
                    0 => meta,
                    1 => self.floor_info_style.over(self.style),
                    2 => self.mid_accent_style.over(self.style),
                    3 => self.warm_warning_style.over(self.style),
                    else => self.hot_danger_style.over(self.style),
                };
                _ = buf.setCell(plot.x + cx, plot.y + ry, shades[lvl], st);
            }
        }

        if (self.focused) {
            const cur_x: u16 = if (fc <= 1) 0 else @intCast((sf * @as(usize, plot.width - 1)) / (fc - 1));
            const cur_inv_y: u16 = if (bc <= 1) 0 else @intCast((sb * @as(usize, plot.height - 1)) / (bc - 1));
            const cur_y: u16 = (plot.height - 1) - cur_inv_y;
            _ = buf.setCell(plot.x + cur_x, plot.y + cur_y, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "spectrogram renders time-by-frequency thermal waterfall and 2D cursor" {
    var sp: Spectrogram = .{
        .title = "Sizzle FFT",
        .max_freq_hz = 8000,
        .frames = &.{
            &.{ -60, -45, -22, -18, -35 },
            &.{ -58, -40, -15, -12, -30 },
            &.{ -55, -32, -10, -8, -24 },
            &.{ -52, -36, -14, -11, -28 },
        },
    };
    try testing.expect(sp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), sp.selected_frame);
    try testing.expect(sp.handleKey(.{ .code = .up }));
    try testing.expectEqual(@as(usize, 1), sp.selected_bin);
    try testing.expect(sp.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 32, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 6));
    defer buf.deinit();
    sp.render(.init(0, 0, 32, 6), &buf);
    try expectRender(testing.allocator, 0, 0, sp, "");
    try expectRender(testing.allocator, 1, 1, Spectrogram{}, "N");
}
