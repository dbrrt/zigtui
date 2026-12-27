//! `PieChart`: shares of a whole, as a pie or a ring.

const canvas = @import("canvas.zig");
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

pub const PieSlice = struct {
    label: []const u8 = "",
    /// Negative values count as 0.
    value: f64,
    style: Style = .{},
};

pub const PieChart = struct {
    slices: []const PieSlice,
    /// Size of the hole, from 0 for a pie to almost 1 for a thin ring.
    hole: f64 = 0,
    /// Written into the hole.
    label: []const u8 = "",
    /// Labels and shares, to the right.
    legend: bool = true,
    label_style: Style = Style.default.withBold(),
    legend_style: Style = .{},

    fn amount(slice: PieSlice) f64 {
        return if (std.math.isFinite(slice.value)) @max(slice.value, 0) else 0;
    }

    fn total(self: PieChart) f64 {
        var sum: f64 = 0;
        for (self.slices) |slice| sum += amount(slice);
        return sum;
    }

    fn legendWidth(self: PieChart, area: Rect) u16 {
        if (!self.legend) return 0;
        var widest: u16 = 0;
        for (self.slices) |slice| widest = @max(widest, text.width(slice.label));
        // "● label 100%" and two blank columns before it.
        const w = widest +| 9;
        return if (w < area.width / 3 * 2) w else 0;
    }

    pub fn render(self: PieChart, area: Rect, buf: *Buffer) void {
        const sum = self.total();
        if (area.isEmpty() or sum == 0) return;
        const legend = self.legendWidth(area);
        const pie: Rect = .init(area.x, area.y, @min(area.width - legend, area.height *| 2), area.height);
        const cx = @as(f64, @floatFromInt(pie.width)) / 2;
        const cy: f64 = @floatFromInt(pie.height);
        const radius = @min(cx, cy);
        for (0..pie.height) |row| {
            for (0..pie.width) |col| {
                var pair: [2]?Color = undefined;
                for (&pair, 0..) |*pixel, half| {
                    const dx = @as(f64, @floatFromInt(col)) + 0.5 - cx;
                    const dy = @as(f64, @floatFromInt(row * 2 + half)) + 0.5 - cy;
                    pixel.* = self.colorAt(dx, dy, radius, sum);
                }
                pixels.draw(buf, pie.x + @as(u16, @intCast(col)), pie.y + @as(u16, @intCast(row)), pair[0], pair[1]);
            }
        }
        const room: u16 = @intFromFloat(@max(0, radius * 2 * std.math.clamp(self.hole, 0, 1) - 2));
        if (text.width(self.label) <= room) {
            const line: Rect = .init(pie.x, pie.y + (pie.height - 1) / 2, pie.width, 1);
            (Content{ .text = self.label }).draw(line, buf, self.label_style, .center, "");
        }
        if (legend > 0) self.renderLegend(.init(pie.right() + 2, area.y, legend - 2, area.height), sum, buf);
    }

    /// Slices start at the top and go around clockwise.
    fn colorAt(self: PieChart, dx: f64, dy: f64, radius: f64, sum: f64) ?Color {
        const distance = std.math.hypot(dx, dy);
        if (distance > radius or distance < radius * self.hole) return null;
        const angle = std.math.atan2(dx, -dy);
        const share = (if (angle < 0) angle + std.math.tau else angle) / std.math.tau * sum;
        var end: f64 = 0;
        var last: usize = 0;
        for (self.slices, 0..) |slice, i| {
            if (amount(slice) == 0) continue;
            end += amount(slice);
            last = i;
            if (share < end) break;
        }
        return canvas.seriesStyle(self.slices[last].style, last).fg;
    }

    fn renderLegend(self: PieChart, area: Rect, sum: f64, buf: *Buffer) void {
        const rows: u16 = @intCast(@min(self.slices.len, area.height));
        const top = area.y + (area.height - rows) / 2;
        for (self.slices[0..rows], 0..) |slice, i| {
            const y = top + @as(u16, @intCast(i));
            _ = buf.setString(area.x, y, "●", 1, canvas.seriesStyle(slice.style, i));
            _ = buf.setString(area.x + 2, y, slice.label, area.width -| 2, self.legend_style);
            var scratch: [8]u8 = undefined;
            const share = std.fmt.bufPrint(&scratch, "{d:>3.0}%", .{amount(slice) / sum * 100}) catch unreachable;
            _ = buf.setString(area.right() - 4, y, share, 4, self.legend_style);
        }
    }
};

test "a pie of two halves, and a ring" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var pie: PieChart = .{ .slices = &.{ .{ .label = "Tea", .value = 1 }, .{ .label = "Mate", .value = 1 }, .{ .value = -4 } }, .legend = false };
    try expectRender(testing.allocator, 8, 4, pie, " ▄████▄\n████████\n████████\n ▀████▀");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 26, 4));
    defer buf.deinit();
    pie.legend = true;
    pie.render(buf.area, &buf);
    try testing.expect(buf.getCell(5, 1).style.fg.eql(.blue));
    try testing.expect(buf.getCell(2, 1).style.fg.eql(.green));
    const row = try @import("../testing.zig").rowText(testing.allocator, &buf, 1);
    defer testing.allocator.free(row);
    try testing.expectEqualStrings("████████  ● Mate  50%", std.mem.trimEnd(u8, row, " "));
    pie.hole = 0.7;
    pie.legend = false;
    pie.label = "42";
    try expectRender(testing.allocator, 12, 6, pie,
        \\  ▄▄████▄▄
        \\ ██▀    ▀██
        \\██   42   ██
        \\██        ██
        \\ ██▄    ▄██
        \\  ▀▀████▀▀
    );
    for (0..14) |w| for (0..5) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        pie.legend = true;
        pie.render(small.area, &small);
    };
}
