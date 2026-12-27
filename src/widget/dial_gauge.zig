//! `DialGauge`: a value on a half circle, with colors for its zones.

const canvas = @import("canvas.zig");
const format = @import("../format.zig");
const gauge = @import("gauge.zig");
const pixels = @import("../pixels.zig");
const Color = style_mod.Color;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const DialGauge = struct {
    value: f64,
    bounds: [2]f64 = .{ 0, 100 },
    /// Styles from a value on, in rising order.
    thresholds: []const gauge.Threshold = &.{},
    /// Written after the value.
    unit: []const u8 = "",
    /// Under the arc, between the two ends of the range.
    label: []const u8 = "",
    filled_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withFg(.bright_black),
    value_style: Style = Style.default.withBold(),
    label_style: Style = Style.default.withDim(),

    /// Inner edge of the arc, as a part of its radius.
    const inner = 0.62;

    fn styleAt(self: DialGauge, value: f64) Style {
        return gauge.levelStyle(self.thresholds, @floatCast(value)) orelse self.filled_style;
    }

    pub fn render(self: DialGauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const below: u16 = @intFromBool(area.height >= 4);
        const rows = area.height - below;
        const width: u16 = @min(area.width, rows *| 4);
        const arc: Rect = .init(area.x + (area.width - width) / 2, area.y + (rows - @min(rows, (width + 3) / 4)), width, @min(rows, (width + 3) / 4));
        const at = canvas.position(self.value, self.bounds);
        const cx = @as(f64, @floatFromInt(arc.width)) / 2;
        const cy: f64 = @floatFromInt(@as(u32, arc.height) * 2);
        const radius = @min(cx, cy);
        for (0..arc.height) |row| {
            for (0..arc.width) |col| {
                var pair: [2]?Color = undefined;
                for (&pair, 0..) |*pixel, half| {
                    const dx = @as(f64, @floatFromInt(col)) + 0.5 - cx;
                    const dy = cy - @as(f64, @floatFromInt(row * 2 + half)) - 0.5;
                    const distance = std.math.hypot(dx, dy);
                    if (distance > radius or distance < radius * inner) {
                        pixel.* = null;
                        continue;
                    }
                    const place = 1 - std.math.atan2(dy, dx) / std.math.pi;
                    const value = self.bounds[0] + place * (self.bounds[1] - self.bounds[0]);
                    pixel.* = if (place <= at) self.styleAt(value).fg else self.unfilled_style.fg;
                }
                pixels.draw(buf, arc.x + @as(u16, @intCast(col)), arc.y + @as(u16, @intCast(row)), pair[0], pair[1]);
            }
        }
        var scratch: [96]u8 = undefined;
        var number: [32]u8 = undefined;
        const shown = std.fmt.bufPrint(&scratch, "{s}{s}", .{ format.compact(self.value, &number), self.unit[0..@min(self.unit.len, 48)] }) catch unreachable;
        const hole: u16 = @intFromFloat(@max(0, radius * inner * 2 - 1));
        if (text.width(shown) <= hole or below == 0)
            (Content{ .text = shown }).draw(.init(arc.x, arc.bottom() - 1, arc.width, 1), buf, self.styleAt(self.value).over(self.value_style), .center, "");
        if (below == 0) return;
        const line: Rect = .init(arc.x, arc.bottom(), arc.width, 1);
        const low = format.compact(self.bounds[0], &number);
        var other: [32]u8 = undefined;
        const high = format.compact(self.bounds[1], &other);
        const ends = @max(text.width(low), text.width(high)) + 1;
        if (ends * 2 > line.width) return;
        (Content{ .text = low }).draw(line, buf, self.label_style, .left, "");
        (Content{ .text = high }).draw(line, buf, self.label_style, .right, "");
        (Content{ .text = self.label }).draw(.init(line.x + ends, line.y, line.width - ends * 2, 1), buf, self.label_style, .center, "…");
    }
};

test "a dial, its value and its zones" {
    const testing = std.testing;
    var dial: DialGauge = .{ .value = 75, .unit = "%", .label = "Oven", .thresholds = &.{.{ .from = 50, .style = Style.default.withFg(.red) }} };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 16, 5));
    defer buf.deinit();
    dial.render(buf.area, &buf);
    const rowText = @import("../testing.zig").rowText;
    const value = try rowText(testing.allocator, &buf, 3);
    defer testing.allocator.free(value);
    try testing.expectEqualStrings("███   75%    ███", value);
    const ends = try rowText(testing.allocator, &buf, 4);
    defer testing.allocator.free(ends);
    try testing.expectEqualStrings("0     Oven   100", ends);
    try testing.expect(buf.getCell(0, 3).style.fg.eql(.green));
    try testing.expect(buf.getCell(9, 0).style.fg.eql(.red));
    try testing.expect(buf.getCell(15, 3).style.fg.eql(.bright_black));
    dial.value = std.math.nan(f64);
    for (0..12) |w| for (0..6) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        dial.render(small.area, &small);
    };
}
