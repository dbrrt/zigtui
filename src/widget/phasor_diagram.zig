//! `PhasorDiagram`: complex-plane rotating phasor vector arrows showing
//! amplitude and phase angle offsets relative to the `0 deg` reference axis.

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

pub const PhasorVector = struct {
    label: []const u8 = "",
    amplitude: f64,
    phase_deg: f64,
};

pub const PhasorDiagram = struct {
    title: []const u8 = "Phasor Diagram",
    vectors: []const PhasorVector = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No phasors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tertiary_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanAmp(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    fn cleanDeg(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -36000, 36000) else 0;
    }

    fn vectorStyle(self: PhasorDiagram, idx: usize) Style {
        return switch (idx % 3) {
            0 => self.primary_accent_style.over(self.style),
            1 => self.secondary_warning_style.over(self.style),
            else => self.tertiary_success_style.over(self.style),
        };
    }

    pub fn handleKey(self: *PhasorDiagram, key: Key) bool {
        const n = self.vectors.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PhasorDiagram, event: MouseEvent, area: Rect) bool {
        const n = self.vectors.len;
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

    pub fn render(self: PhasorDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.vectors.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_amp: f64 = 1e-6;
        for (self.vectors) |vec| {
            max_amp = @max(max_amp, cleanAmp(vec.amplitude));
        }

        const sel = @min(self.selected, self.vectors.len - 1);
        const sv = self.vectors[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var abuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}: {s}@{s}deg",
                .{
                    if (sv.label.len > 0) sv.label else "V",
                    format.compact(cleanAmp(sv.amplitude), &abuf),
                    format.compact(cleanDeg(sv.phase_deg), &pbuf),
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
        const x_ext = 1.12 * (dw / sz);
        const y_ext = 1.12 * (dh / sz);

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -x_ext, x_ext };
        dots.y_bounds = .{ -y_ext, y_ext };

        // Unit reference circle and quadrature axes.
        dots.style = self.axis_style.over(self.style);
        dots.line(-1.0, 0, 1.0, 0);
        dots.line(0, -1.0, 0, 1.0);
        const ring_steps: usize = 32;
        var px: f64 = 1.0;
        var py: f64 = 0.0;
        for (1..ring_steps + 1) |ri| {
            const ang = (@as(f64, @floatFromInt(ri)) / @as(f64, @floatFromInt(ring_steps))) * std.math.tau;
            const nx = @cos(ang);
            const ny = @sin(ang);
            dots.line(px, py, nx, ny);
            px = nx;
            py = ny;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Phasor vectors with open arrowheads.
        for (self.vectors, 0..) |vec, vi| {
            const r = cleanAmp(vec.amplitude) / max_amp;
            const rad = cleanDeg(vec.phase_deg) * (std.math.pi / 180.0);
            const tx = r * @cos(rad);
            const ty = r * @sin(rad);
            const vst = self.vectorStyle(vi);
            dots.style = vst;
            dots.line(0, 0, tx, ty);
            if (r > 0.12) {
                const head = @min(0.16, r * 0.28);
                const back_l = rad + std.math.pi - 0.45;
                const back_r = rad + std.math.pi + 0.45;
                dots.line(tx, ty, tx + head * @cos(back_l), ty + head * @sin(back_l));
                dots.line(tx, ty, tx + head * @cos(back_r), ty + head * @sin(back_r));
            }
        }

        // Vector tip markers and short labels.
        for (self.vectors, 0..) |vec, vi| {
            const r = cleanAmp(vec.amplitude) / max_amp;
            const rad = cleanDeg(vec.phase_deg) * (std.math.pi / 180.0);
            const tx = r * @cos(rad);
            const ty = r * @sin(rad);
            const nx = std.math.clamp((tx + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((ty + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const is_sel = (vi == sel) and self.focused;
            const glyph = if (is_sel) "◆" else "●";
            const st = if (is_sel) self.selected_style.over(self.style) else self.vectorStyle(vi);
            _ = buf.setCell(plot.x + cx, plot.y + cy, glyph, st);

            if (vec.label.len > 0 and cx + 2 < plot.width) {
                const tag_rect: Rect = .init(plot.x + cx + 1, plot.y + cy, @min(@as(u16, 4), plot.width - cx - 1), 1);
                rows.cut(tag_rect, vec.label, self.label_style.over(self.style), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "phasor diagram renders amplitude and phase vectors from origin" {
    var pd: PhasorDiagram = .{
        .title = "3-Phase Oven",
        .vectors = &.{
            .{ .label = "L1", .amplitude = 230, .phase_deg = 0 },
            .{ .label = "L2", .amplitude = 228, .phase_deg = -120 },
            .{ .label = "L3", .amplitude = 231, .phase_deg = 120 },
        },
    };
    try testing.expect(pd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), pd.selected);
    try testing.expect(pd.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    pd.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, pd, "");
    try expectRender(testing.allocator, 1, 1, PhasorDiagram{}, "N");
}
