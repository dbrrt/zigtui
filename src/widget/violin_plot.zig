//! `ViolinPlot`: mirrored kernel-density curves per group with median and
//! interquartile markers along a shared value axis.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ViolinGroup = struct {
    label: []const u8,
    min: f64 = 0,
    q1: f64,
    median: f64,
    q3: f64,
    max: f64 = 1,
    /// Relative density samples from `min` to `max`.
    density: []const f64 = &.{},
};

pub const ViolinPlot = struct {
    title: []const u8 = "Violin",
    groups: []const ViolinGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_axis: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    body_accent_style: Style = Style.default.withFg(.cyan),
    iqr_info_style: Style = Style.default.withFg(.cyan).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn bounds(self: ViolinPlot) [2]f64 {
        var lo: f64 = std.math.inf(f64);
        var hi: f64 = -std.math.inf(f64);
        for (self.groups) |g| {
            for ([_]f64{ g.min, g.q1, g.median, g.q3, g.max }) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        if (!std.math.isFinite(lo) or !std.math.isFinite(hi)) return .{ 0, 1 };
        if (hi <= lo) return .{ lo - 0.5, lo + 0.5 };
        return .{ lo, hi };
    }

    fn sampleDensity(g: ViolinGroup, val: f64) f64 {
        const gmin = @min(clean(g.min), clean(g.max));
        const gmax = @max(clean(g.min), clean(g.max));
        if (val < gmin or val > gmax) return 0;
        const span = gmax - gmin;
        if (g.density.len == 0) {
            if (span <= 0) return 1;
            const med = clean(g.median);
            const half = @max(span * 0.35, 1e-6);
            const z = (val - med) / half;
            return @exp(-0.5 * z * z);
        }
        var max_d: f64 = 0;
        for (g.density) |raw_d| {
            const cd = clean(raw_d);
            if (cd > max_d) max_d = cd;
        }
        if (max_d <= 0) return 0;
        if (g.density.len == 1 or span <= 0) return std.math.clamp(clean(g.density[0]) / max_d, 0, 1);

        const frac = std.math.clamp((val - gmin) / span, 0, 1);
        const pos = frac * @as(f64, @floatFromInt(g.density.len - 1));
        const idx: usize = @intFromFloat(@floor(pos));
        const next_idx = @min(idx + 1, g.density.len - 1);
        const d0 = @max(0.0, clean(g.density[idx]));
        const d1 = @max(0.0, clean(g.density[next_idx]));
        const interp = d0 + (d1 - d0) * (pos - @floor(pos));
        return std.math.clamp(interp / max_d, 0, 1);
    }

    fn plotRect(self: ViolinPlot, area: Rect) Rect {
        const top: u16 = @intFromBool(self.show_header and area.height >= 4);
        const bot: u16 = @intFromBool(area.height >= 3);
        const left: u16 = if (self.show_axis and area.width >= 12) 5 else 0;
        return .init(
            area.x + left,
            area.y + top,
            area.width -| left,
            area.height -| (top + bot),
        );
    }

    /// Left/Right moves between violin groups.
    pub fn handleKey(self: *ViolinPlot, key: Key) bool {
        const n = self.groups.len;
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

    pub fn handleMouse(self: *ViolinPlot, event: MouseEvent, area: Rect) bool {
        const n = @min(self.groups.len, 32);
        if (n == 0 or area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const plot = self.plotRect(area);
        if (plot.isEmpty() or event.col < plot.x) return false;
        const slot_w = @max(@as(u16, 1), plot.width / @as(u16, @intCast(n)));
        const idx = @min(@as(usize, (event.col - plot.x) / slot_w), n - 1);
        self.selected = idx;
        return true;
    }

    pub fn render(self: ViolinPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const axis = self.axis_style.over(self.style);

        const n = @min(self.groups.len, 32);
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.selected, n - 1);
        const sel_g = self.groups[cur];

        if (self.show_header and area.height >= 4) {
            var m_buf: [32]u8 = undefined;
            var q1_buf: [32]u8 = undefined;
            var q3_buf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} med {s} [{s}..{s}]",
                .{
                    sel_g.label,
                    format.compact(clean(sel_g.median), &m_buf),
                    format.compact(clean(sel_g.q1), &q1_buf),
                    format.compact(clean(sel_g.q3), &q3_buf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = self.plotRect(area);
        if (plot.isEmpty()) return;
        const b = self.bounds();

        if (plot.x > area.x) {
            var ry: u16 = 0;
            while (ry < plot.height) : (ry += 1) {
                _ = buf.setCell(plot.x - 1, plot.y + ry, "│", axis);
            }
            var hi_buf: [32]u8 = undefined;
            var lo_buf: [32]u8 = undefined;
            const hi_s = format.compact(b[1], &hi_buf);
            const lo_s = format.compact(b[0], &lo_buf);
            rows.cut(.init(area.x, plot.y, plot.x - 1 - area.x, 1), hi_s, axis, buf);
            if (plot.height >= 2) {
                rows.cut(.init(area.x, plot.bottom() - 1, plot.x - 1 - area.x, 1), lo_s, axis, buf);
            }
        }

        const slot_w = plot.width / @as(u16, @intCast(n));
        if (slot_w == 0) return;
        const denom: f64 = @floatFromInt(@max(plot.height - 1, 1));

        for (self.groups[0..n], 0..) |g, gi| {
            const gx = plot.x + @as(u16, @intCast(gi)) * slot_w;
            const gw = @min(slot_w, plot.right() - gx);
            if (gw == 0) continue;
            const cx = gx + gw / 2;
            const half_w: u16 = (gw -| 1) / 2;
            const is_sel = gi == cur and self.focused;

            const med_frac = std.math.clamp((clean(g.median) - b[0]) / (b[1] - b[0]), 0, 1);
            const med_row: u16 = @intFromFloat(@round((1.0 - med_frac) * denom));
            const q1_lo = @min(clean(g.q1), clean(g.q3));
            const q3_hi = @max(clean(g.q1), clean(g.q3));

            var ry: u16 = 0;
            while (ry < plot.height) : (ry += 1) {
                const py = plot.y + ry;
                const t = 1.0 - @as(f64, @floatFromInt(ry)) / denom;
                const val = b[0] + t * (b[1] - b[0]);
                const d = sampleDensity(g, val);
                if (d > 0) {
                    const wing: u16 = @intFromFloat(@round(d * @as(f64, @floatFromInt(half_w))));
                    const in_iqr = val >= q1_lo and val <= q3_hi;
                    const fill_glyph: []const u8 = if (in_iqr) "▓" else "░";
                    const fill_st = if (in_iqr)
                        self.iqr_info_style.over(self.style)
                    else
                        self.body_accent_style.over(self.style);
                    const lx = @max(gx, cx -| wing);
                    const rx = @min(gx + gw - 1, cx +| wing);
                    if (rx >= lx) {
                        buf.fill(.init(lx, py, rx - lx + 1, 1), fill_glyph, fill_st);
                    }
                    _ = buf.setCell(cx, py, if (in_iqr) "┃" else "│", fill_st);
                }
            }
            const my = plot.y + @min(med_row, plot.height - 1);
            const med_st = if (is_sel) self.selected_style.over(self.style) else self.median_warning_style.over(self.style);
            _ = buf.setCell(cx, my, "◆", med_st);

            if (area.height >= 3 and plot.bottom() < area.bottom()) {
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else meta;
                const lw = @min(text.width(g.label), gw);
                const lx = gx + (gw - lw) / 2;
                rows.cut(.init(lx, area.bottom() - 1, gw - (lx - gx), 1), g.label, lbl_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "violin plot renders mirrored density curves, median markers and labels" {
    var vp: ViolinPlot = .{
        .title = "Prep Latency (s)",
        .groups = &.{
            .{ .label = "Broth", .min = 10, .q1 = 20, .median = 30, .q3 = 40, .max = 50, .density = &.{ 0.2, 0.7, 1.0, 0.6, 0.2 } },
            .{ .label = "Grill", .min = 15, .q1 = 25, .median = 35, .q3 = 45, .max = 50, .density = &.{ 0.3, 0.8, 1.0, 0.5 } },
        },
    };
    try expectRender(
        testing.allocator,
        29,
        7,
        vp,
        \\Prep L… Broth med 30 [20..40]
        \\50  │     ░│░       ░░░│░░░
        \\    │   ▓▓▓┃▓▓▓   ▓▓▓▓▓┃▓▓▓▓▓
        \\    │ ▓▓▓▓▓◆▓▓▓▓▓  ▓▓▓▓◆▓▓▓▓
        \\    │  ▓▓▓▓┃▓▓▓▓    ░░░│░░░
        \\10  │     ░│░
        \\        Broth       Grill
        ,
    );
    try testing.expect(vp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), vp.selected);
    try expectRender(testing.allocator, 0, 0, vp, "");
    try expectRender(testing.allocator, 1, 1, ViolinPlot{}, "N");
}
