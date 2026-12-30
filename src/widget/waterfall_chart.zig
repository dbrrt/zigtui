//! `WaterfallChart`: what adds to a sum and what takes from it, each step
//! starting where the last one ended.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const WaterfallStep = struct {
    label: []const u8 = "",
    /// Added to the sum. For a total, it is left out.
    change: f64 = 0,
    /// Draws the sum so far from zero.
    is_total: bool = false,
};

pub const WaterfallChart = struct {
    steps: []const WaterfallStep = &.{},
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    down_style: Style = Style.default.withFg(.red),
    total_style: Style = Style.default.withFg(.blue),
    line_style: Style = Style.default.withDim(),

    /// The sum after a step.
    pub fn sumAt(self: WaterfallChart, i: usize) f64 {
        var sum: f64 = 0;
        const end = @min(i +| 1, self.steps.len);
        for (self.steps[0..end]) |step| {
            if (!step.is_total and std.math.isFinite(step.change)) {
                sum = std.math.clamp(sum + step.change, -1e100, 1e100);
            }
        }
        return sum;
    }

    pub fn render(self: WaterfallChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.steps.len == 0) return;
        buf.fill(area, " ", self.style);

        const label_row: u16 = @intFromBool(area.height >= 3);
        const plot: Rect = .init(area.x, area.y, area.width, area.height - label_row);
        if (plot.isEmpty()) return;

        var lo: f64 = 0;
        var hi: f64 = 0;
        for (0..self.steps.len) |i| {
            const after = self.sumAt(i);
            const before = if (self.steps[i].is_total or i == 0) 0 else self.sumAt(i - 1);
            lo = @min(lo, @min(before, after));
            hi = @max(hi, @max(before, after));
        }
        if (!(hi > lo)) hi = lo + 1;

        if (lo <= 0 and hi >= 0) {
            const zy = rowAt(0, plot, lo, hi);
            buf.fill(.init(plot.x, zy, plot.width, 1), "─", self.line_style.over(self.style));
        }

        const n: u16 = @intCast(@min(self.steps.len, plot.width));
        if (n == 0) return;
        const slot_w: u16 = @max(1, plot.width / n);
        const bar_w: u16 = if (slot_w >= 4) slot_w - 2 else if (slot_w >= 2) slot_w - 1 else 1;

        var prev_row: ?u16 = null;
        var prev_right: u16 = plot.x;

        for (0..n) |i| {
            const step = self.steps[i];
            const after = self.sumAt(i);
            const before = if (step.is_total or i == 0) 0 else self.sumAt(i - 1);
            const sx = plot.x + @as(u16, @intCast(i)) * slot_w;
            if (sx >= plot.right()) break;
            const bw = @min(bar_w, plot.right() - sx);

            const r0 = rowAt(before, plot, lo, hi);
            const r1 = rowAt(after, plot, lo, hi);
            const top_r = @min(r0, r1);
            const bot_r = @max(r0, r1);

            if (prev_row) |pr| if (sx > prev_right) {
                buf.fill(.init(prev_right, pr, sx - prev_right, 1), "┈", self.line_style.over(self.style));
            };

            const delta = if (std.math.isFinite(step.change)) step.change else 0;
            const st = (if (step.is_total)
                self.total_style
            else if (delta < 0)
                self.down_style
            else
                self.up_style).over(self.style);
            const glyph = if (step.is_total) "▒" else if (delta < 0) "▓" else "█";

            var ry = top_r;
            while (ry <= bot_r) : (ry += 1) {
                buf.fill(.init(sx, ry, bw, 1), glyph, st);
            }

            if (plot.height >= 2) {
                const shown = if (step.is_total) after else delta;
                var num_buf: [24]u8 = undefined;
                var lbl_buf: [32]u8 = undefined;
                const s = format.compact(shown, &num_buf);
                const prefix: []const u8 = if (!step.is_total and shown > 0) "+" else "";
                const txt = std.fmt.bufPrint(&lbl_buf, "{s}{s}", .{ prefix, s }) catch s;
                const vy = if (!step.is_total and delta < 0 and bot_r + 1 < plot.bottom())
                    bot_r + 1
                else if (top_r > plot.y)
                    top_r - 1
                else
                    top_r;
                _ = buf.setString(sx, vy, txt, @min(slot_w, plot.right() - sx), st);
            }

            if (label_row > 0) {
                const max_lw = @min(slot_w -| @as(u16, @intFromBool(slot_w > 1)), plot.right() - sx);
                _ = buf.setString(sx, area.bottom() - 1, step.label, max_lw, self.style);
            }

            prev_row = r1;
            prev_right = sx + bw;
        }
    }

    fn rowAt(value: f64, plot: Rect, lo: f64, hi: f64) u16 {
        if (plot.height <= 1) return plot.y;
        const span = hi - lo;
        const t = if (std.math.isFinite(span) and span > 0) std.math.clamp((value - lo) / span, 0, 1) else 0;
        const up: u16 = @intFromFloat(@round(t * @as(f64, @floatFromInt(plot.height - 1))));
        return plot.bottom() - 1 - up;
    }
};

test "waterfall chart sums changes and totals" {
    const testing = std.testing;
    const chart: WaterfallChart = .{
        .steps = &.{
            .{ .label = "food", .change = 38_000 },
            .{ .label = "drinks", .change = 17_500 },
            .{ .label = "earned", .is_total = true },
            .{ .label = "staff", .change = -21_000 },
            .{ .label = "left", .is_total = true },
        },
    };
    try testing.expectEqual(@as(f64, 55_500), chart.sumAt(2));
    try testing.expectEqual(@as(f64, 34_500), chart.sumAt(4));

    var buf = try Buffer.init(testing.allocator, .init(0, 0, 40, 8));
    defer buf.deinit();
    chart.render(buf.area, &buf);
}
