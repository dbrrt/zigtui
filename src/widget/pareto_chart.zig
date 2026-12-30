//! `ParetoChart`: causes in the order they come in, with each bar's share and
//! the running total so the vital few stand apart from the rest.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ParetoItem = struct {
    label: []const u8 = "",
    value: f64 = 0,
};

pub const ParetoChart = struct {
    items: []const ParetoItem = &.{},
    /// Running share up to which causes count among the vital few.
    cutoff: f64 = 0.8,
    style: Style = .{},
    /// Bars up to and including the item that crosses `cutoff`.
    vital_style: Style = Style.default.withFg(.yellow),
    bar_style: Style = Style.default.withFg(.blue),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e300) else 0;
    }

    /// Sum of positive finite values.
    pub fn total(self: ParetoChart) f64 {
        var sum: f64 = 0;
        for (self.items) |it| sum += clean(it.value);
        return sum;
    }

    /// Running share from `0` to `1` at `index`.
    pub fn cumulative(self: ParetoChart, index: usize) f64 {
        const sum = self.total();
        if (!(sum > 0) or self.items.len == 0) return 0;
        var acc: f64 = 0;
        for (self.items[0..@min(index + 1, self.items.len)]) |it| acc += clean(it.value);
        return std.math.clamp(acc / sum, 0, 1);
    }

    pub fn render(self: ParetoChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.items.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.items, "label", area.width / 3);
        const sum = self.total();
        var top: f64 = 0;
        for (self.items) |it| top = @max(top, clean(it.value));
        if (!(top > 0)) top = 1;
        const limit = std.math.clamp(if (std.math.isFinite(self.cutoff)) self.cutoff else 0.8, 0, 1);
        const meta = self.meta_style.over(self.style);
        const track = self.unfilled_style.over(self.style);

        var prev_cum: f64 = 0;
        for (self.items, 0..) |item, i| {
            if (i >= area.height) break;
            const val = clean(item.value);
            const cum = if (sum > 0) std.math.clamp(prev_cum + val / sum, 0, 1) else 0;
            const vital = sum > 0 and prev_cum < limit;
            prev_cum = cum;

            var rest = rows.column(rows.rowRect(area, i), item.label, names, self.style, buf);
            var num_buf: [24]u8 = undefined;
            var tail_buf: [40]u8 = undefined;
            const v_str = format.compact(val, &num_buf);
            const tail = std.fmt.bufPrint(&tail_buf, "{s:>4} · {d:>3.0}%", .{ v_str, cum * 100 }) catch "";
            const st = (if (vital) self.vital_style else self.bar_style).over(self.style);
            rest = rows.right(rest, tail, 4, if (vital) st else meta, buf);
            if (rest.isEmpty()) continue;

            rows.bar(rest, std.math.clamp(val / top, 0, 1), st, track, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pareto running shares and vital cutoff" {
    const chart: ParetoChart = .{
        .items = &.{
            .{ .label = "cold broth", .value = 50 },
            .{ .label = "slow bill", .value = 35 },
            .{ .label = "noisy", .value = 15 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 0.85), chart.cumulative(1), 0.001);
    try expectRender(testing.allocator, 38, 3, chart,
        \\cold broth ━━━━━━━━━━━━━━━   50 ·  50%
        \\slow bill  ━━━━━━━━━━━────   35 ·  85%
        \\noisy      ━━━━━──────────   15 · 100%
    );
    try expectRender(testing.allocator, 0, 0, chart, "");
    try expectRender(testing.allocator, 1, 1, chart, "");
}
