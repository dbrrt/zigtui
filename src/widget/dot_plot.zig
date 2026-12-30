//! `DotPlot`: multi-series Cleveland dot plot comparing several series markers
//! per category along a shared horizontal scale.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const DotGroup = struct {
    label: []const u8 = "",
    values: []const f64 = &.{},
};

const markers = [_][]const u8{ "●", "◆", "▲", "■" };

pub const DotPlot = struct {
    groups: []const DotGroup = &.{},
    series: []const []const u8 = &.{},
    show_range: bool = true,
    show_legend: bool = true,
    style: Style = .{},
    a_style: Style = Style.default.withFg(.cyan).withBold(),
    b_style: Style = Style.default.withFg(.yellow).withBold(),
    c_style: Style = Style.default.withFg(.magenta).withBold(),
    d_style: Style = Style.default.withFg(.green).withBold(),
    range_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),

    fn seriesStyle(self: DotPlot, idx: usize) Style {
        const s = switch (idx % 4) {
            0 => self.a_style,
            1 => self.b_style,
            2 => self.c_style,
            else => self.d_style,
        };
        return s.over(self.style);
    }

    fn cell(value: f64, low: f64, high: f64, width: u16) u16 {
        if (width <= 1) return 0;
        const half_span = high * 0.5 - low * 0.5;
        const raw = if (half_span > 0) (value * 0.5 - low * 0.5) / half_span else 0.5;
        const part = if (std.math.isFinite(raw)) std.math.clamp(raw, 0, 1) else 0;
        return @intFromFloat(@round(part * @as(f64, @floatFromInt(width - 1))));
    }

    pub fn render(self: DotPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.groups.len == 0) return;
        buf.fill(area, " ", self.style);

        var low = std.math.inf(f64);
        var high = -std.math.inf(f64);
        for (self.groups) |grp| for (grp.values) |v| {
            if (!std.math.isFinite(v)) continue;
            low = @min(low, v);
            high = @max(high, v);
        };
        if (!std.math.isFinite(low) or !std.math.isFinite(high)) {
            low = 0;
            high = 1;
        }

        const legend = self.show_legend and area.height > 1 and self.series.len > 0;
        const limit = area.height - @intFromBool(legend);
        const names = rows.widest(self.groups, "label", area.width / 3);
        const track_st = self.track_style.over(self.style);
        const range_st = self.range_style.over(self.style);

        for (self.groups[0..@min(self.groups.len, limit)], 0..) |grp, i| {
            const rest = rows.column(rows.rowRect(area, i), grp.label, names, self.style, buf);
            if (rest.isEmpty()) continue;
            buf.fill(rest, "·", track_st);

            if (self.show_range and grp.values.len > 1) {
                var min_x: u16 = rest.width;
                var max_x: u16 = 0;
                var count: usize = 0;
                for (grp.values) |v| {
                    if (!std.math.isFinite(v)) continue;
                    const x = cell(v, low, high, rest.width);
                    min_x = @min(min_x, x);
                    max_x = @max(max_x, x);
                    count += 1;
                }
                if (count > 1 and max_x > min_x) {
                    buf.fill(rows.first(rows.skip(rest, min_x), max_x - min_x + 1), "─", range_st);
                }
            }

            for (grp.values, 0..) |v, s_idx| {
                if (!std.math.isFinite(v)) continue;
                const x = cell(v, low, high, rest.width);
                _ = rows.left(rows.skip(rest, x), markers[s_idx % markers.len], self.seriesStyle(s_idx), buf);
            }
        }

        if (!legend) return;
        var line = rows.rowRect(area, @min(self.groups.len, area.height - 1));
        for (self.series, 0..) |name, s_idx| {
            if (line.isEmpty()) break;
            if (s_idx > 0) line = rows.skip(line, 2);
            line = rows.left(line, markers[s_idx % markers.len], self.seriesStyle(s_idx), buf);
            line = rows.skip(line, 1);
            line = rows.left(line, name, self.style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "multi-series dot plot markers, range span and legend" {
    const plot: DotPlot = .{
        .series = &.{ "lunch", "dinner", "late" },
        .groups = &.{
            .{ .label = "ramen", .values = &.{ 20, 100, 60 } },
            .{ .label = "gyoza", .values = &.{ 0, 80, 40 } },
        },
    };
    try expectRender(testing.allocator, 27, 3, plot,
        \\ramen ····●───────▲───────◆
        \\gyoza ●───────▲───────◆····
        \\● lunch  ◆ dinner  ▲ late
    );
    try expectRender(testing.allocator, 0, 0, plot, "");
    try expectRender(testing.allocator, 1, 1, plot, "");
}
