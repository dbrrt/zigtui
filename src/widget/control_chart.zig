//! `ControlChart`: statistical process control series with mean centerline,
//! upper and lower control limits, and out-of-bounds points flagged with `!`.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ControlChart = struct {
    values: []const f64 = &.{},
    mean: f64 = 0,
    ucl: f64 = 1,
    lcl: f64 = -1,
    title: []const u8 = "",
    show_summary: bool = true,
    show_limits: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    guide_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    const cap = 1e150;

    fn clampFinite(v: f64, fallback: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -cap, cap) else fallback;
    }

    fn limits(self: ControlChart) struct { mean: f64, low: f64, high: f64 } {
        const m = clampFinite(self.mean, 0);
        const u = clampFinite(self.ucl, m + 1);
        const l = clampFinite(self.lcl, m - 1);
        return .{ .mean = m, .low = @min(u, l), .high = @max(u, l) };
    }

    /// Count of finite sample points outside `[lcl, ucl]`.
    pub fn violations(self: ControlChart) usize {
        const lim = self.limits();
        var out: usize = 0;
        for (self.values) |v| {
            if (!std.math.isFinite(v)) continue;
            const cv = std.math.clamp(v, -cap, cap);
            if (cv > lim.high or cv < lim.low) out += 1;
        }
        return out;
    }

    fn rowOf(value: f64, min_y: f64, max_y: f64, height: u16) u16 {
        if (height <= 1) return 0;
        const span = max_y - min_y;
        const norm = if (span > 0) std.math.clamp((value - min_y) / span, 0, 1) else 0.5;
        const inv = 1.0 - norm;
        return @intFromFloat(@round(inv * @as(f64, @floatFromInt(height - 1))));
    }

    pub fn render(self: ControlChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.values.len == 0) return;

        const lim = self.limits();
        const meta = self.meta_style.over(self.style);
        const has_summary = self.show_summary and area.height > 1;
        if (has_summary) {
            var top = rows.rowRect(area, 0);
            const out_count = self.violations();
            if (out_count > 0) {
                top = rows.rightFmt(top, 6, "! {d} out", .{out_count}, self.danger_style.over(self.style), buf);
            } else {
                top = rows.right(top, "in control", 6, meta, buf);
            }
            if (self.title.len > 0) {
                top = rows.left(top, self.title, self.title_style.over(self.style), buf);
                top = rows.left(top, " ", self.style, buf);
            }
            var m_buf: [32]u8 = undefined;
            var l_buf: [32]u8 = undefined;
            var u_buf: [32]u8 = undefined;
            _ = rows.leftFmt(
                top,
                "μ {s} [{s}‥{s}]",
                .{
                    format.compact(lim.mean, &m_buf),
                    format.compact(lim.low, &l_buf),
                    format.compact(lim.high, &u_buf),
                },
                meta,
                buf,
            );
        }

        const plot = rows.below(area, @intFromBool(has_summary));
        if (plot.isEmpty()) return;

        var min_y = @min(lim.low, lim.mean);
        var max_y = @max(lim.high, lim.mean);
        for (self.values) |v| {
            if (!std.math.isFinite(v)) continue;
            const cv = std.math.clamp(v, -cap, cap);
            min_y = @min(min_y, cv);
            max_y = @max(max_y, cv);
        }
        if (!(max_y > min_y)) {
            min_y -= 1;
            max_y += 1;
        }

        const has_gutter = self.show_limits and plot.width >= 14 and plot.height >= 3;
        const gutter_w: u16 = if (has_gutter) 5 else 0;
        const canvas = rows.skip(plot, gutter_w);
        if (canvas.isEmpty()) return;

        const ucl_r = rowOf(lim.high, min_y, max_y, canvas.height);
        const mean_r = rowOf(lim.mean, min_y, max_y, canvas.height);
        const lcl_r = rowOf(lim.low, min_y, max_y, canvas.height);

        if (has_gutter) {
            var r: u16 = 0;
            while (r < plot.height) : (r += 1) {
                const tag = if (r == ucl_r)
                    "UCL │"
                else if (r == mean_r)
                    "  μ │"
                else if (r == lcl_r)
                    "LCL │"
                else
                    "    │";
                const st = if (r == ucl_r or r == lcl_r) self.warning_style.over(self.style) else meta;
                _ = rows.left(rows.rowRect(plot, r), tag, st, buf);
            }
        }

        if (self.show_limits) {
            const warn_st = self.warning_style.over(self.style);
            const guide_st = self.guide_style.over(self.style);
            buf.fill(rows.rowRect(canvas, mean_r), "─", guide_st);
            if (ucl_r != mean_r) buf.fill(rows.rowRect(canvas, ucl_r), "┈", warn_st);
            if (lcl_r != mean_r and lcl_r != ucl_r) buf.fill(rows.rowRect(canvas, lcl_r), "┈", warn_st);
        }

        const ok_st = self.accent_style.over(self.style);
        const bad_st = self.danger_style.over(self.style);
        const cols: usize = @min(self.values.len, canvas.width);
        var i: usize = 0;
        while (i < cols) : (i += 1) {
            const src_idx = if (self.values.len <= canvas.width)
                i
            else
                i * self.values.len / cols;
            const v = self.values[src_idx];
            if (!std.math.isFinite(v)) continue;
            const cv = std.math.clamp(v, -cap, cap);
            const r = rowOf(cv, min_y, max_y, canvas.height);
            const out = cv > lim.high or cv < lim.low;
            const x: u16 = canvas.x + @as(u16, @intCast(i));
            _ = buf.setCell(x, canvas.y + r, if (out) "!" else "•", if (out) bad_st else ok_st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "control chart plots limits, centerline and out-of-control spikes" {
    const chart: ControlChart = .{
        .title = "Broth °C",
        .mean = 90,
        .lcl = 85,
        .ucl = 95,
        .values = &.{ 90, 91, 98, 89, 82, 90 },
    };
    try testing.expectEqual(@as(usize, 2), chart.violations());
    try expectRender(testing.allocator, 38, 6, chart,
        \\Broth °C μ 90 [85‥95]          ! 2 out
        \\    │  !
        \\UCL │┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈
        \\  μ │••─•─•───────────────────────────
        \\LCL │┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈
        \\    │    !
    );
    try expectRender(testing.allocator, 0, 0, chart, "");
    try expectRender(testing.allocator, 1, 1, chart, "•");
}
