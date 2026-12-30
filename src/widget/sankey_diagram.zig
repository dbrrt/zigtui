//! `SankeyDiagram`: how much flows from the things on the left to those on
//! the right, in bands as thick as the amount.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SankeyLink = struct {
    /// Indices of `sources` and `targets`.
    from: usize = 0,
    to: usize = 0,
    value: f64 = 0,
};

pub const SankeyDiagram = struct {
    sources: []const []const u8 = &.{},
    targets: []const []const u8 = &.{},
    /// The first 64 are drawn.
    links: []const SankeyLink = &.{},
    /// One for each source, starting over when there are more.
    colors: []const Color = &.{ .blue, .green, .yellow, .magenta, .cyan, .red },
    style: Style = .{},
    label_style: Style = .{},

    const max_links = 64;
    const Band = struct { left: f64, right: f64, thick: f64, color: Color };

    fn valueOf(link: SankeyLink) f64 {
        return if (link.value > 0) @min(link.value, 1e200) else 0;
    }

    fn sum(links: []const SankeyLink, comptime side: []const u8, at: usize) f64 {
        var total: f64 = 0;
        for (links) |link| {
            if (@field(link, side) == at) total += valueOf(link);
        }
        return total;
    }

    fn widestOf(names: []const []const u8, max: u16) u16 {
        var w: u16 = 0;
        for (names) |name| w = @max(w, text.width(name));
        return @min(w, max);
    }

    /// Where the things of one side start, in half rows with a gap between.
    fn startOf(links: []const SankeyLink, comptime side: []const u8, at: usize, scale: f64) f64 {
        var y: f64 = 0;
        for (0..at) |i| y += sum(links, side, i) * scale + 1;
        return y;
    }

    pub fn render(self: SankeyDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.sources.len == 0 or self.targets.len == 0) return;
        buf.fill(area, " ", self.style);
        const links = self.links[0..@min(self.links.len, max_links)];
        const names = widestOf(self.sources, area.width / 4);
        const others = widestOf(self.targets, area.width / 4);
        const plot = rows.first(rows.skip(area, names + 1), area.width -| (names + others + 2));
        var total: f64 = 0;
        for (links) |link| total += valueOf(link);
        const halves = @as(f64, @floatFromInt(area.height)) * 2;
        const gaps: f64 = @floatFromInt(@max(self.sources.len, self.targets.len) - 1);
        if (!(total > 0) or halves <= gaps or plot.isEmpty()) return;
        const scale = (halves - gaps) / total;
        var bands: [max_links]Band = undefined;
        var len: usize = 0;
        for (links, 0..) |link, i| {
            if (link.from >= self.sources.len or link.to >= self.targets.len) continue;
            bands[len] = .{
                .left = startOf(links, "from", link.from, scale) + sum(links[0..i], "from", link.from) * scale,
                .right = startOf(links, "to", link.to, scale) + sum(links[0..i], "to", link.to) * scale,
                .thick = valueOf(link) * scale,
                .color = if (self.colors.len > 0) self.colors[link.from % self.colors.len] else .default,
            };
            len += 1;
        }
        for (0..plot.width) |x| {
            const t = (@as(f64, @floatFromInt(x)) + 0.5) / @as(f64, @floatFromInt(plot.width));
            // Flat at both ends.
            const bend = t * t * (3 - 2 * t);
            for (0..plot.height) |y| {
                const upper = hit(bands[0..len], bend, y * 2);
                const lower = hit(bands[0..len], bend, y * 2 + 1);
                const cell = rows.first(rows.skip(rows.rowRect(plot, y), x), 1);
                if (upper) |a| {
                    const st = Style.default.withFg(a).over(self.style);
                    if (lower) |b| {
                        if (a.eql(b)) buf.fill(cell, "█", st) else buf.fill(cell, "▀", st.withBg(b));
                    } else buf.fill(cell, "▀", st);
                } else if (lower) |b| buf.fill(cell, "▄", Style.default.withFg(b).over(self.style));
            }
        }
        const st = self.label_style.over(self.style);
        for (self.sources, 0..) |name, i| if (middle(links, "from", i, scale, area.height)) |y| {
            rows.cut(rows.first(rows.rowRect(area, y), names), name, st, buf);
        };
        for (self.targets, 0..) |name, i| if (middle(links, "to", i, scale, area.height)) |y| {
            rows.cut(rows.skip(rows.rowRect(area, y), names + plot.width + 2), name, st, buf);
        };
    }

    /// The row in the middle of a thing, or null when nothing flows.
    fn middle(links: []const SankeyLink, comptime side: []const u8, at: usize, scale: f64, height: u16) ?u16 {
        const thick = sum(links, side, at) * scale;
        if (!(thick > 0)) return null;
        const y = (startOf(links, side, at, scale) + thick / 2) / 2;
        return @intFromFloat(@min(@floor(y), @as(f64, @floatFromInt(height - 1))));
    }

    fn hit(bands: []const Band, bend: f64, half: usize) ?Color {
        const y = @as(f64, @floatFromInt(half)) + 0.5;
        for (bands) |band| {
            const top = band.left + (band.right - band.left) * bend;
            if (y >= top and y < top + band.thick) return band.color;
        }
        return null;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bands as thick as what flows" {
    const diagram: SankeyDiagram = .{ .sources = &.{"in"}, .targets = &.{ "a", "b" }, .links = &.{
        .{ .value = 4 },
        .{ .to = 1, .value = 1 },
    } };
    try expectRender(testing.allocator, 10, 3, diagram,
        \\   █████
        \\in █████ a
        \\   ▀▀▀▄▄ b
    );
}
