//! `Heatmap`: a matrix with a color for each value, or the days of a year.

const canvas = @import("canvas.zig");
const format = @import("../format.zig");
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

pub const Heatmap = struct {
    /// Rows of values. Null, or a missing one, is left blank.
    values: []const []const ?f64 = &.{},
    /// One value per day, used instead of `values`. Each column is a week.
    days: []const ?f64 = &.{},
    /// Row of the first day, 0 to 6.
    first_weekday: u3 = 0,
    row_labels: []const []const u8 = &.{},
    /// One per column. A label may run on over blank ones after it, as the
    /// month names of a year do.
    column_labels: []const []const u8 = &.{},
    /// Defaults to the smallest and the largest value.
    bounds: ?[2]f64 = null,
    /// From the lowest value to the highest.
    colors: []const Color.Rgb = &default_colors,
    column_width: u16 = 2,
    gap: u16 = 0,
    /// Write the values into the cells.
    show_values: bool = false,
    /// Add a row that explains the colors.
    show_scale: bool = false,
    /// First column shown.
    offset: usize = 0,
    label_style: Style = Style.default.withDim(),

    pub const default_colors = [_]Color.Rgb{
        .{ .r = 22, .g = 37, .b = 58 },   .{ .r = 30, .g = 80, .b = 125 },
        .{ .r = 40, .g = 145, .b = 160 }, .{ .r = 120, .g = 205, .b = 130 },
        .{ .r = 250, .g = 230, .b = 80 },
    };

    pub fn rowCount(self: Heatmap) usize {
        return if (self.days.len > 0) 7 else self.values.len;
    }

    pub fn columnCount(self: Heatmap) usize {
        if (self.days.len > 0) return (self.days.len + self.first_weekday + 6) / 7;
        var n: usize = 0;
        for (self.values) |row| n = @max(n, row.len);
        return n;
    }

    pub fn valueAt(self: Heatmap, row: usize, column: usize) ?f64 {
        if (self.days.len > 0) {
            const day = column * 7 + row;
            if (day < self.first_weekday or day - self.first_weekday >= self.days.len) return null;
            return self.days[day - self.first_weekday];
        }
        if (row >= self.values.len or column >= self.values[row].len) return null;
        return self.values[row][column];
    }

    fn range(self: Heatmap) [2]f64 {
        if (self.bounds) |bounds| return bounds;
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        for (0..self.rowCount()) |r| for (0..self.columnCount()) |c| {
            const v = self.valueAt(r, c) orelse continue;
            if (!std.math.isFinite(v)) continue;
            lo = @min(lo, v);
            hi = @max(hi, v);
        };
        return canvas.usableRange(lo, hi);
    }

    /// The color at a place from 0 to 1.
    pub fn colorAt(self: Heatmap, at: f64) Color.Rgb {
        if (self.colors.len == 0) return .{ .r = 0, .g = 0, .b = 0 };
        const place = std.math.clamp(at, 0, 1) * @as(f64, @floatFromInt(self.colors.len - 1));
        const i: usize = @intFromFloat(@floor(place));
        const a = self.colors[i];
        const b = self.colors[@min(i + 1, self.colors.len - 1)];
        const t = place - @floor(place);
        return .{ .r = mix(a.r, b.r, t), .g = mix(a.g, b.g, t), .b = mix(a.b, b.b, t) };
    }

    fn mix(a: u8, b: u8, t: f64) u8 {
        const from: f64 = @floatFromInt(a);
        return @intFromFloat(@round(from + (@as(f64, @floatFromInt(b)) - from) * t));
    }

    fn cellStyle(self: Heatmap, at: f64) Style {
        const c = self.colorAt(at);
        const bright = @as(u32, c.r) * 3 + @as(u32, c.g) * 6 + c.b > 1280;
        return .{ .bg = .{ .rgb = c }, .fg = if (bright) .black else .bright_white };
    }

    pub fn render(self: Heatmap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.column_width == 0) return;
        var gutter: u16 = 0;
        for (self.row_labels) |label| gutter = @max(gutter, text.width(label) +| 1);
        if (gutter >= area.width) gutter = 0;
        const top: u16 = @intFromBool(self.column_labels.len > 0 and area.height > 1);
        const below: u16 = @intFromBool(self.show_scale and area.height > top + 1);
        const cells: Rect = .init(area.x + gutter, area.y + top, area.width - gutter, area.height - top - below);
        const bounds = self.range();
        const step = self.column_width +| self.gap;
        const columns = self.columnCount();

        var free_from: u16 = cells.x;
        for (self.offset..@max(columns, self.offset)) |column| {
            const dx = (column - self.offset) * step;
            if (dx + self.column_width > cells.width) break;
            const x = cells.x + @as(u16, @intCast(dx));
            if (top > 0 and column < self.column_labels.len and self.column_labels[column].len > 0 and x >= free_from)
                free_from = buf.setString(x, area.y, self.column_labels[column], cells.right() - x, self.label_style) + 1;
            for (0..@min(self.rowCount(), cells.height)) |row| {
                const value = self.valueAt(row, column) orelse continue;
                if (std.math.isNan(value)) continue;
                const st = self.cellStyle(canvas.position(value, bounds));
                const cell: Rect = .init(x, cells.y + @as(u16, @intCast(row)), self.column_width, 1);
                buf.fill(cell, " ", st);
                if (!self.show_values) continue;
                var scratch: [32]u8 = undefined;
                (Content{ .text = format.compact(value, &scratch) }).draw(cell, buf, st, .center, "");
            }
        }
        if (gutter > 0) for (self.row_labels[0..@min(self.row_labels.len, cells.height)], 0..) |label, i| {
            _ = buf.setString(area.x, cells.y + @as(u16, @intCast(i)), label, gutter, self.label_style);
        };
        if (below > 0) self.renderScale(.init(cells.x, cells.bottom(), cells.width, 1), bounds, buf);
    }

    fn renderScale(self: Heatmap, area: Rect, bounds: [2]f64, buf: *Buffer) void {
        const steps = 10;
        var scratch: [32]u8 = undefined;
        var x = buf.setString(area.x, area.y, format.compact(bounds[0], &scratch), area.width, self.label_style);
        x = @min(x + 1, area.right());
        for (0..steps) |i| {
            if (x >= area.right()) return;
            _ = buf.setCell(x, area.y, " ", self.cellStyle(@as(f64, @floatFromInt(i)) / (steps - 1)));
            x += 1;
        }
        x = @min(x + 1, area.right());
        _ = buf.setString(x, area.y, format.compact(bounds[1], &scratch), area.right() - x, self.label_style);
    }
};

test "a matrix and the days of a year" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    const map: Heatmap = .{
        .values = &.{ &.{ 0, 5, null }, &.{ 10, 2.5, 7 } },
        .row_labels = &.{ "Mon", "Tue" },
        .column_labels = &.{ "9h", "", "11h" },
        .column_width = 4,
        .show_values = true,
        .show_scale = true,
    };
    try expectRender(testing.allocator, 20, 4, map, "    9h      11h\nMon  0   5\nTue  10 2.5  7\n    0            10");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 18, 4));
    defer buf.deinit();
    map.render(buf.area, &buf);
    try testing.expect(buf.getCell(4, 1).style.bg.eql(.{ .rgb = Heatmap.default_colors[0] }));
    try testing.expect(buf.getCell(4, 2).style.bg.eql(.{ .rgb = Heatmap.default_colors[4] }));
    try testing.expect(buf.getCell(12, 1).style.bg.eql(.default));

    const days: [10]?f64 = @splat(1);
    const year: Heatmap = .{ .days = &days, .first_weekday = 3 };
    try testing.expectEqual(2, year.columnCount());
    try testing.expectEqual(null, year.valueAt(2, 0));
    try testing.expectEqual(1, year.valueAt(3, 0));
    try testing.expectEqual(1, year.valueAt(5, 1));
    try testing.expectEqual(null, year.valueAt(6, 1));
    for (0..6) |w| for (0..5) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        map.render(small.area, &small);
        year.render(small.area, &small);
    };
}
