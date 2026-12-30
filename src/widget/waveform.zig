//! `Waveform`: audio amplitude envelope rendered with sub-cell eighth-blocks,
//! a scrubbable playhead line, and named region markers.

const bars = @import("../bars.zig");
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

pub const WaveformMarker = struct {
    /// Normalized position in `0.0..1.0`.
    position: f64,
    label: []const u8,
};

pub const Waveform = struct {
    title: []const u8 = "",
    samples: []const f64 = &.{},
    markers: []const WaveformMarker = &.{},
    playhead: f64 = 0,
    duration_ms: u64 = 0,
    playing: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No audio",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    played_accent_style: Style = Style.default.withFg(.cyan),
    playhead_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    marker_success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    fn cleanUnit(v: f64) f64 {
        if (!std.math.isFinite(v)) return 0;
        return std.math.clamp(v, 0, 1);
    }

    fn cleanAmp(v: f64) f64 {
        if (!std.math.isFinite(v)) return 0;
        return @min(@abs(v), 1);
    }

    fn colForRatio(ratio: f64, width: u16) u16 {
        if (width <= 1) return 0;
        const r = cleanUnit(ratio);
        const max_idx: f64 = @floatFromInt(width - 1);
        return @intFromFloat(@round(r * max_idx));
    }

    pub fn handleKey(self: *Waveform, key: Key) bool {
        if (!self.focused) return false;
        const cur = cleanUnit(self.playhead);
        if (key.matches(' ', .{})) {
            self.playing = !self.playing;
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.playhead = @max(0, cur - 0.05);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.playhead = @min(1, cur + 0.05);
            return true;
        }
        if (key.is(.home)) {
            self.playhead = 0;
            return true;
        }
        if (key.is(.end)) {
            self.playhead = 1;
            return true;
        }
        if (key.matches('[', .{}) and self.markers.len > 0) {
            var best: ?f64 = null;
            for (self.markers) |m| {
                const p = cleanUnit(m.position);
                if (p + 1e-6 < cur and (best == null or p > best.?)) best = p;
            }
            if (best) |p| self.playhead = p;
            return true;
        }
        if (key.matches(']', .{}) and self.markers.len > 0) {
            var best: ?f64 = null;
            for (self.markers) |m| {
                const p = cleanUnit(m.position);
                if (p > cur + 1e-6 and (best == null or p < best.?)) best = p;
            }
            if (best) |p| self.playhead = p;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *Waveform, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press) or event.isLeft(.drag)) {
            if (area.width <= 1) {
                self.playhead = 0;
            } else {
                const num: f64 = @floatFromInt(event.col - area.x);
                const den: f64 = @floatFromInt(area.width - 1);
                self.playhead = std.math.clamp(num / den, 0, 1);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: Waveform, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.samples.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const ph = cleanUnit(self.playhead);
        const has_hdr = self.show_header and area.height >= 2;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const icon: []const u8 = if (self.playing) "▶ " else "⏸ ";
            hdr = rows.left(hdr, icon, self.played_accent_style.over(self.style), buf);
            if (self.duration_ms > 0) {
                const dur = @min(self.duration_ms, 86_400_000 * 365);
                const cur_ms: u64 = @intFromFloat(@round(ph * @as(f64, @floatFromInt(dur))));
                var c_buf: [32]u8 = undefined;
                var d_buf: [32]u8 = undefined;
                hdr = rows.rightFmt(
                    hdr,
                    4,
                    "{s}/{s}",
                    .{ format.duration(cur_ms, &c_buf), format.duration(dur, &d_buf) },
                    meta,
                    buf,
                );
            }
            if (self.title.len > 0) {
                rows.cut(hdr, self.title, self.title_style.over(self.style), buf);
            }
        }

        const wave = rows.below(area, @intFromBool(has_hdr));
        if (wave.isEmpty()) return;

        const has_marker_row = self.markers.len > 0 and wave.height >= 2;
        const bars_area = rows.below(wave, @intFromBool(has_marker_row));
        if (has_marker_row) {
            const mrow_y = wave.y;
            const mst = self.marker_success_style.over(self.style);
            for (self.markers) |m| {
                const mc = colForRatio(m.position, wave.width);
                const mx = wave.x + mc;
                _ = buf.setCell(mx, mrow_y, "▾", mst);
                if (m.label.len > 0 and mx + 1 < wave.right()) {
                    _ = buf.setString(mx + 1, mrow_y, m.label, wave.right() - (mx + 1), mst);
                }
            }
        }

        if (bars_area.isEmpty()) return;
        const ph_col = colForRatio(ph, bars_area.width);
        const max_eighths: u32 = @as(u32, bars_area.height) * 8;
        const n = self.samples.len;
        const w_usize: usize = bars_area.width;

        var c: u16 = 0;
        while (c < bars_area.width) : (c += 1) {
            const s0 = (@as(usize, c) * n) / w_usize;
            const s1 = @max(s0 + 1, ((@as(usize, c) + 1) * n) / w_usize);
            var peak: f64 = 0;
            for (self.samples[s0..@min(s1, n)]) |s| peak = @max(peak, cleanAmp(s));

            const lane: Rect = .init(bars_area.x + c, bars_area.y, 1, bars_area.height);
            if (c == ph_col) {
                var ry: u16 = bars_area.y;
                while (ry < bars_area.bottom()) : (ry += 1) {
                    _ = buf.setCell(bars_area.x + c, ry, "┃", self.playhead_warning_style.over(self.style));
                }
                continue;
            }
            const eighths: u32 = @intFromFloat(@round(peak * @as(f64, @floatFromInt(max_eighths))));
            const st = if (c < ph_col) self.played_accent_style.over(self.style) else meta;
            bars.draw(buf, lane, .up, 0, @max(eighths, @as(u32, @intFromBool(peak > 0))), st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "waveform renders amplitude bars, markers, playhead and seeks" {
    var wf: Waveform = .{
        .title = "loop.wav",
        .samples = &.{ 0.25, 0.5, 0.75, 1.0, 0.5, 0.75, 1.0, 0.5, 0.25 },
        .markers = &.{
            .{ .position = 0.0, .label = "in" },
            .{ .position = 0.75, .label = "cue" },
        },
        .playhead = 0.5,
        .duration_ms = 40_000,
        .playing = true,
    };
    try expectRender(
        testing.allocator,
        25,
        4,
        wf,
        \\▶ loop.wav        20s/40s
        \\▾in               ▾cue
        \\      ▄▄▄███┃ ▄▄▄███
        \\▄▄▄█████████┃██████████▄▄
        ,
    );
    try testing.expect(wf.handleKey(.{ .code = .{ .char = ']' } }));
    try testing.expectApproxEqAbs(@as(f64, 0.75), wf.playhead, 0.001);
    try testing.expect(wf.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expect(!wf.playing);
    try testing.expect(wf.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 25, 4)));
    try testing.expectApproxEqAbs(@as(f64, 0.0), wf.playhead, 0.001);
    try expectRender(testing.allocator, 0, 0, wf, "");
    try expectRender(testing.allocator, 1, 1, Waveform{}, "N");
}
