//! `FunnelChart`: how many get from one step to the next, and where most of
//! them are lost.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const FunnelStep = struct {
    label: []const u8 = "",
    value: f64 = 0,
};

pub const FunnelChart = struct {
    steps: []const FunnelStep = &.{},
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.blue),
    /// The step that loses the largest part.
    worst_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e300) else 0;
    }

    /// The part of the step before that is left, or null for the first one.
    pub fn kept(self: FunnelChart, i: usize) ?f64 {
        if (i == 0 or i >= self.steps.len) return null;
        const prev = clean(self.steps[i - 1].value);
        if (!(prev > 0)) return 0;
        const k = clean(self.steps[i].value) / prev;
        return if (std.math.isFinite(k)) std.math.clamp(k, 0, 1) else 0;
    }

    /// The step that loses the largest part of the one before it.
    pub fn worst(self: FunnelChart) ?usize {
        var best_i: ?usize = null;
        var lowest: f64 = 1;
        for (1..self.steps.len) |i| {
            const k = self.kept(i) orelse continue;
            if (k < lowest) {
                lowest = k;
                best_i = i;
            }
        }
        return best_i;
    }

    pub fn render(self: FunnelChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.steps.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.steps, "label", area.width / 3);
        var top: f64 = 0;
        for (self.steps) |s| top = @max(top, clean(s.value));
        if (!(top > 0)) top = 1;
        const worst_idx = self.worst();

        for (self.steps, 0..) |step, i| {
            if (i >= area.height) break;
            var rest = rows.column(rows.rowRect(area, i), step.label, names, self.style, buf);
            var num_buf: [24]u8 = undefined;
            var meta_buf: [40]u8 = undefined;
            const v_str = format.compact(clean(step.value), &num_buf);
            const meta = if (self.kept(i)) |k|
                std.fmt.bufPrint(&meta_buf, "{s} ({d:.0}%)", .{ v_str, k * 100 }) catch v_str
            else
                v_str;
            rest = rows.right(rest, meta, 4, self.meta_style.over(self.style), buf);
            if (rest.isEmpty()) continue;

            const share = std.math.clamp(clean(step.value) / top, 0, 1);
            const bw: u16 = @max(@as(u16, @intFromBool(clean(step.value) > 0)), @as(u16, @intFromFloat(@round(share * @as(f64, @floatFromInt(rest.width))))));
            const w = @min(bw, rest.width);
            const x = rest.x + (rest.width - w) / 2;
            const is_worst = worst_idx != null and worst_idx.? == i;
            const st = (if (is_worst) self.worst_style else self.bar_style).over(self.style);
            if (w > 0) buf.fill(.init(x, rest.y, w, 1), if (is_worst) "▓" else "█", st);
        }
    }
};

test "funnel chart finds steepest drop" {
    const testing = std.testing;
    const chart: FunnelChart = .{
        .steps = &.{
            .{ .label = "walked by", .value = 4200 },
            .{ .label = "read the menu", .value = 2600 },
            .{ .label = "came in", .value = 740 },
            .{ .label = "ordered", .value = 690 },
        },
    };
    try testing.expectEqual(@as(?usize, 2), chart.worst());

    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 4));
    defer buf.deinit();
    chart.render(buf.area, &buf);
}
