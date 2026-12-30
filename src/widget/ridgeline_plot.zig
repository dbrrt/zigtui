//! `RidgelinePlot`: the shapes of many distributions, one behind the other.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Ridge = struct {
    label: []const u8 = "",
    /// How much there is from the lowest to the highest value, evenly spread.
    values: []const f64 = &.{},
    color: Color = .blue,
};

pub const RidgelinePlot = struct {
    /// The first one is at the back.
    ridges: []const Ridge = &.{},
    /// Rows that a ridge can reach up, over the ones behind it.
    height: u16 = 3,
    /// Titles spread evenly from the left to the right end.
    ticks: []const []const u8 = &.{},
    style: Style = .{},
    label_style: Style = Style.default.withDim(),

    /// The value at a place between 0 and 1, between two of the values.
    fn at(values: []const f64, place: f64) f64 {
        if (values.len == 0) return 0;
        const x = place * @as(f64, @floatFromInt(values.len - 1));
        const i: usize = @intFromFloat(@floor(x));
        const a = values[i];
        const b = values[@min(i + 1, values.len - 1)];
        return a + (b - a) * (x - @floor(x));
    }

    pub fn render(self: RidgelinePlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.ridges.len == 0 or self.height == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.ridges, "label", area.width / 3);
        const foot: u16 = @intFromBool(self.ticks.len > 0 and area.height > 2);
        const plot = rows.skip(Rect.init(area.x, area.y, area.width, area.height - foot), names + @intFromBool(names > 0));
        const reach = @min(self.height, plot.height);
        const room = plot.height - reach;
        for (self.ridges, 0..) |ridge, i| {
            const down = if (self.ridges.len > 1) i * room / (self.ridges.len - 1) else room;
            const lane: Rect = .init(plot.x, plot.y + @as(u16, @intCast(down)), plot.width, reach);
            const ground = rows.rowRect(area, down + reach - 1);
            rows.cut(rows.first(ground, names), ridge.label, self.style, buf);
            var top: f64 = 0;
            for (ridge.values) |v| {
                if (std.math.isFinite(v)) top = @max(top, v);
            }
            const st = Style.default.withFg(ridge.color).over(self.style);
            const eighths: f64 = @floatFromInt(@as(u32, reach) * 8);
            for (0..plot.width) |x| {
                const place = if (plot.width > 1) @as(f64, @floatFromInt(x)) / @as(f64, @floatFromInt(plot.width - 1)) else 0;
                const part = at(ridge.values, place) / top;
                const n: u32 = if (part > 0) @intFromFloat(@round(@min(part, 1) * eighths)) else 0;
                const column: Rect = .init(lane.x + @as(u16, @intCast(x)), lane.y, 1, lane.height);
                // An empty cell between a ridge and the ones behind it.
                const cells = @min(n / 8 + 1, lane.height);
                if (n >= 8) buf.fill(.init(column.x, column.bottom() - cells, 1, cells), " ", self.style);
                bars.draw(buf, column, .up, 0, @max(n, 1), st);
            }
        }
        if (foot == 0) return;
        const line = rows.skip(rows.rowRect(area, area.height - 1), plot.x - area.x);
        for (self.ticks, 0..) |tick, i| {
            const w = text.width(tick);
            if (w > line.width) continue;
            const x = if (self.ticks.len > 1) @as(usize, line.width - w) * i / (self.ticks.len - 1) else 0;
            _ = rows.left(rows.skip(line, x), tick, self.label_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "one behind the other" {
    const plot: RidgelinePlot = .{ .height = 2, .ridges = &.{
        .{ .label = "a", .values = &.{ 0, 4, 0 } },
        .{ .label = "b", .values = &.{ 4, 0, 4 } },
    } };
    try expectRender(testing.allocator, 5, 3, plot,
        \\   █
        \\a ███
        \\b █▁█
    );
}
