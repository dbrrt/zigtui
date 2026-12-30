//! `BulletChart`: a value against its goal, with the ranges that count as bad,
//! fair and good behind it.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Bullet = struct {
    label: []const u8 = "",
    value: f64 = 0,
    goal: ?f64 = null,
    max: f64 = 100,
    /// Where one range ends and the next one starts, from low to high.
    ranges: []const f64 = &.{},
    unit: []const u8 = "",
};

pub const BulletChart = struct {
    bullets: []const Bullet = &.{},
    style: Style = .{},
    /// The value once it reached the goal.
    good_style: Style = Style.default.withFg(.green),
    value_style: Style = Style.default.withFg(.blue),
    goal_style: Style = Style.default.withFg(.red),
    range_style: Style = Style.default.withDim(),

    pub fn render(self: BulletChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.bullets.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.bullets, "label", area.width / 3);
        const band_glyphs = [_][]const u8{ "▓", "▒", "░" };
        for (self.bullets, 0..) |b, i| {
            if (i >= area.height) break;
            var rest = rows.column(rows.rowRect(area, i), b.label, names, self.style, buf);
            var num_buf: [32]u8 = undefined;
            var txt_buf: [48]u8 = undefined;
            const v_clean = clean(b.value);
            const v_str = format.compact(v_clean, &num_buf);
            const right_txt = std.fmt.bufPrint(&txt_buf, "{s}{s}", .{ v_str, b.unit }) catch v_str;
            rest = rows.right(rest, right_txt, 6, self.style, buf);
            if (rest.isEmpty()) continue;

            const top = scaleMax(b);
            const band_st = self.range_style.over(self.style);
            buf.fill(rest, "░", band_st);
            var prev: u16 = 0;
            for (b.ranges, 0..) |r, bi| {
                const to = cells(r, top, rest.width);
                if (to > prev) {
                    buf.fill(rows.first(rows.skip(rest, prev), to - prev), band_glyphs[@min(bi, band_glyphs.len - 1)], band_st);
                    prev = to;
                }
            }

            const reached = if (b.goal) |g| std.math.isFinite(g) and v_clean >= g else false;
            const bar_st = (if (reached) self.good_style else self.value_style).over(self.style);
            const eighths: u32 = @intFromFloat(@round(part(v_clean, top) * @as(f64, @floatFromInt(@as(u32, rest.width) * 8))));
            bars.draw(buf, rest, .right, 0, eighths, bar_st);

            if (b.goal) |g| if (std.math.isFinite(g)) {
                const gx: u16 = @intFromFloat(@round(part(g, top) * @as(f64, @floatFromInt(rest.width - 1))));
                _ = buf.setCell(rest.x + gx, rest.y, "┃", self.goal_style.over(self.style));
            };
        }
    }

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e300) else 0;
    }

    fn scaleMax(b: Bullet) f64 {
        var hi = clean(b.max);
        hi = @max(hi, clean(b.value));
        if (b.goal) |g| hi = @max(hi, clean(g));
        for (b.ranges) |r| hi = @max(hi, clean(r));
        return if (hi > 0) hi else 1;
    }

    fn part(v: f64, top: f64) f64 {
        if (!(top > 0) or !std.math.isFinite(v)) return 0;
        const t = clean(v) / top;
        return if (std.math.isFinite(t)) std.math.clamp(t, 0, 1) else 0;
    }

    fn cells(v: f64, top: f64, width: u16) u16 {
        return @intFromFloat(@round(part(v, top) * @as(f64, @floatFromInt(width))));
    }
};

test "bullet chart draws ranges, value and goal" {
    const testing = std.testing;
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 30, 2));
    defer buf.deinit();
    const chart: BulletChart = .{
        .bullets = &.{
            .{ .label = "covers", .value = 148, .goal = 160, .max = 200, .ranges = &.{ 80, 140 } },
            .{ .label = "bill", .value = 34, .goal = 30, .max = 45, .ranges = &.{ 18, 28 }, .unit = "€" },
        },
    };
    chart.render(buf.area, &buf);
    var saw_goal = false;
    for (buf.cells) |cell| {
        if (std.mem.eql(u8, cell.bytes(), "┃")) saw_goal = true;
    }
    try testing.expect(saw_goal);
}
