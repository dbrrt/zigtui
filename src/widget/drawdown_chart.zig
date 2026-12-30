//! `DrawdownChart`: underwater peak-to-trough percentage equity drawdown curve
//! (`<= 0%`) highlighting the deepest drawdown trough (`✕`) and recovery.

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

pub const DrawdownChart = struct {
    title: []const u8 = "Drawdown",
    /// Cumulative equity or NAV series (`> 0`).
    equity: []const f64 = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No equity",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_danger_style: Style = Style.default.withFg(.red).withBold(),
    fill_warning_style: Style = Style.default.withFg(.yellow),
    trough_marker_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_pts: usize = 128;

    fn cleanEq(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 1e-6) @min(v, 1e12) else 1.0;
    }

    pub fn computeDrawdowns(self: DrawdownChart, out: *[max_pts]f64) struct { len: usize, trough_idx: usize, max_dd_pct: f64 } {
        const n = @min(self.equity.len, max_pts);
        if (n == 0) return .{ .len = 0, .trough_idx = 0, .max_dd_pct = 0 };
        var peak = cleanEq(self.equity[0]);
        var trough_idx: usize = 0;
        var worst: f64 = 0;
        for (0..n) |i| {
            const eq = cleanEq(self.equity[i]);
            peak = @max(peak, eq);
            const dd = ((eq - peak) / peak) * 100.0;
            out[i] = dd;
            if (dd < worst) {
                worst = dd;
                trough_idx = i;
            }
        }
        return .{ .len = n, .trough_idx = trough_idx, .max_dd_pct = worst };
    }

    pub fn handleKey(self: *DrawdownChart, key: Key) bool {
        const n = @min(self.equity.len, max_pts);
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

    pub fn handleMouse(self: *DrawdownChart, event: MouseEvent, area: Rect) bool {
        const n = @min(self.equity.len, max_pts);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const rel: usize = event.col - area.x;
        self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
        return true;
    }

    pub fn render(self: DrawdownChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var dds: [max_pts]f64 = undefined;
        const stats = self.computeDrawdowns(&dds);
        const n = stats.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const y_lo = @min(-1.0, stats.max_dd_pct * 1.12);
        const sel = @min(self.selected, n - 1);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var cbuf: [20]u8 = undefined;
            var mbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "t{d}: {s}% max={s}%",
                .{
                    sel + 1,
                    format.compact(dds[sel], &cbuf),
                    format.compact(stats.max_dd_pct, &mbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const x_hi: f64 = if (n > 1) @floatFromInt(n - 1) else 1.0;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, x_hi };
        dots.y_bounds = .{ y_lo, 0.5 };

        // High-water-mark `0%` ceiling line.
        dots.style = self.axis_style.over(self.style);
        dots.line(0, 0, x_hi, 0);

        // Underwater vertical shading stems from `0%` down to `dd[i]`.
        dots.style = self.fill_warning_style.over(self.style);
        for (0..n) |i| {
            if (dds[i] < -0.05) {
                const xi: f64 = @floatFromInt(i);
                dots.line(xi, 0, xi, dds[i]);
            }
        }

        // Underwater drawdown boundary curve.
        dots.style = self.curve_danger_style.over(self.style);
        dots.point(0, dds[0]);
        for (1..n) |i| {
            dots.line(@floatFromInt(i - 1), dds[i - 1], @floatFromInt(i), dds[i]);
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);
        const y_span = 0.5 - y_lo;

        // Maximum drawdown trough marker (`✕`).
        const tx_nx = std.math.clamp(@as(f64, @floatFromInt(stats.trough_idx)) / x_hi, 0, 1);
        const ty_ny = std.math.clamp((dds[stats.trough_idx] - y_lo) / y_span, 0, 1);
        const tcx: u16 = @intFromFloat(@round(tx_nx * w_max));
        const tcy: u16 = @intFromFloat(@round((1.0 - ty_ny) * h_max));
        _ = buf.setCell(plot.x + tcx, plot.y + tcy, "✕", self.trough_marker_style.over(self.style));

        if (self.focused) {
            const nx = std.math.clamp(@as(f64, @floatFromInt(sel)) / x_hi, 0, 1);
            const ny = std.math.clamp((dds[sel] - y_lo) / y_span, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "drawdown chart computes peak-to-trough underwater percentages" {
    var dd: DrawdownChart = .{
        .title = "Pantry Fund Underwater",
        .equity = &.{ 100, 108, 112, 104, 96, 101, 110, 115 },
    };
    var out: [DrawdownChart.max_pts]f64 = undefined;
    const stats = dd.computeDrawdowns(&out);
    try testing.expectEqual(@as(usize, 4), stats.trough_idx);
    try testing.expect(stats.max_dd_pct < -14.0);
    try testing.expect(dd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), dd.selected);
    try testing.expect(dd.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 40, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 40, 7));
    defer buf.deinit();
    dd.render(.init(0, 0, 40, 7), &buf);
    try expectRender(testing.allocator, 0, 0, dd, "");
    try expectRender(testing.allocator, 1, 1, DrawdownChart{}, "N");
}
