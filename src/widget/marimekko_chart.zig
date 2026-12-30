//! `MarimekkoChart`: variable-width stacked columns where horizontal width
//! encodes category total and vertical segments encode sub-shares.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const MekkoColumn = struct {
    label: []const u8 = "",
    segments: []const f64 = &.{},
};

const fills = [_][]const u8{ "█", "▓", "▒", "░" };

pub const MarimekkoChart = struct {
    columns: []const MekkoColumn = &.{},
    series: []const []const u8 = &.{},
    show_labels: bool = true,
    show_legend: bool = true,
    gap: u16 = 1,
    style: Style = .{},
    a_accent_style: Style = Style.default.withFg(.cyan),
    b_accent_style: Style = Style.default.withFg(.yellow),
    c_accent_style: Style = Style.default.withFg(.green),
    d_accent_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),

    pub const max_columns = 32;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e100) else 0;
    }

    fn seriesStyle(self: MarimekkoChart, idx: usize) Style {
        const s = switch (idx % 4) {
            0 => self.a_accent_style,
            1 => self.b_accent_style,
            2 => self.c_accent_style,
            else => self.d_accent_style,
        };
        return s.over(self.style);
    }

    fn colTotal(col: MekkoColumn) f64 {
        var sum: f64 = 0;
        for (col.segments) |v| sum += clean(v);
        return sum;
    }

    pub fn render(self: MarimekkoChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.columns.len == 0) return;
        buf.fill(area, " ", self.style);

        const count = @min(self.columns.len, max_columns);
        var totals: [max_columns]f64 = @splat(0);
        var grand: f64 = 0;
        for (self.columns[0..count], 0..) |col, i| {
            totals[i] = colTotal(col);
            grand += totals[i];
        }
        if (!(grand > 0)) return;

        const has_legend = self.show_legend and self.series.len > 0 and area.height > 2;
        const avail_after_legend = area.height - @intFromBool(has_legend);
        const has_labels = self.show_labels and avail_after_legend > 1;
        const plot_h = avail_after_legend - @intFromBool(has_labels);
        if (plot_h == 0) return;

        const raw_gaps: u64 = @as(u64, count -| 1) * @as(u64, self.gap);
        const eff_gap: u16 = if (raw_gaps < area.width) self.gap else 0;
        const usable_w: u16 = area.width - @as(u16, @intCast(@min(@as(u64, area.width), @as(u64, count -| 1) * @as(u64, eff_gap))));
        if (usable_w == 0) return;

        const meta = self.meta_style.over(self.style);
        var acc_total: f64 = 0;
        var prev_cells: u16 = 0;
        var x = area.x;

        for (self.columns[0..count], 0..) |col, i| {
            acc_total += totals[i];
            const target_cells: u16 = if (i + 1 == count)
                usable_w
            else
                @intFromFloat(@round(std.math.clamp(acc_total / grand, 0, 1) * @as(f64, @floatFromInt(usable_w))));
            const col_w = target_cells -| prev_cells;
            prev_cells = target_cells;

            if (col_w > 0 and x < area.right()) {
                const w = @min(col_w, area.right() - x);
                const c_sum = totals[i];
                if (c_sum > 0) {
                    var seg_acc: f64 = 0;
                    var y_prev: u16 = 0;
                    for (col.segments, 0..) |seg_v, s_idx| {
                        const val = clean(seg_v);
                        if (!(val > 0)) continue;
                        seg_acc += val;
                        const y_end: u16 = @intFromFloat(@round(std.math.clamp(seg_acc / c_sum, 0, 1) * @as(f64, @floatFromInt(plot_h))));
                        const seg_h = y_end -| y_prev;
                        if (seg_h > 0 and y_prev < plot_h) {
                            const h = @min(seg_h, plot_h - y_prev);
                            buf.fill(
                                .init(x, area.y + y_prev, w, h),
                                fills[s_idx % fills.len],
                                self.seriesStyle(s_idx),
                            );
                        }
                        y_prev = y_end;
                    }
                }
                if (has_labels) {
                    rows.cut(.init(x, area.y + plot_h, w, 1), col.label, meta, buf);
                }
                x +|= w +| eff_gap;
            }
        }

        if (!has_legend) return;
        var leg = rows.rowRect(area, area.height - 1);
        for (self.series, 0..) |name, s_idx| {
            if (leg.isEmpty()) break;
            if (s_idx > 0) leg = rows.skip(leg, 2);
            leg = rows.left(leg, fills[s_idx % fills.len], self.seriesStyle(s_idx), buf);
            leg = rows.skip(leg, 1);
            leg = rows.left(leg, name, self.style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "marimekko variable-width columns, stacked shares and legend" {
    const chart: MarimekkoChart = .{
        .series = &.{ "dine", "take" },
        .columns = &.{
            .{ .label = "dinner", .segments = &.{ 30, 30 } },
            .{ .label = "lunch", .segments = &.{ 30, 10 } },
        },
    };
    try expectRender(testing.allocator, 21, 6, chart,
        \\████████████ ████████
        \\████████████ ████████
        \\▓▓▓▓▓▓▓▓▓▓▓▓ ████████
        \\▓▓▓▓▓▓▓▓▓▓▓▓ ▓▓▓▓▓▓▓▓
        \\dinner       lunch
        \\█ dine  ▓ take
    );
    try expectRender(testing.allocator, 0, 0, chart, "");
    try expectRender(testing.allocator, 1, 1, chart, "█");
}
