//! `Gauge`: a progress bar with an optional centered label.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// A style that applies from `from` on.
pub const Threshold = struct { from: f32, style: Style };

/// The style of the last threshold reached, or null before the first.
pub fn levelStyle(thresholds: []const Threshold, value: f32) ?Style {
    var found: ?Style = null;
    for (thresholds) |threshold| {
        if (value >= threshold.from) found = threshold.style;
    }
    return found;
}

pub fn clamp(ratio: f32) f32 {
    return if (std.math.isNan(ratio)) 0 else std.math.clamp(ratio, 0, 1);
}

/// The cells covered at `step` by a block that moves to and fro, or stays in
/// the middle when it has to hold still.
pub fn bounce(step: usize, length: u16, still: bool) [2]u16 {
    const size = @max(1, length / 4);
    const travel = length -| size;
    if (travel == 0) return .{ 0, length };
    if (still) return .{ travel / 2, travel / 2 + size };
    const at = step % (@as(usize, travel) * 2);
    const start: u16 = @intCast(if (at > travel) @as(usize, travel) * 2 - at else at);
    return .{ start, start + size };
}

pub const Gauge = struct {
    /// Progress in [0, 1]; values outside are clamped.
    ratio: f32,
    style: Style = .{},
    filled_style: Style = Style.default.withReverse(),
    label: []const u8 = "",
    /// Character used for the filled portion. The default relies on the
    /// background color; set it to "█" for a solid bar instead.
    filled_symbol: []const u8 = " ",
    /// A vertical bar fills from the bottom.
    direction: enum { horizontal, vertical } = .horizontal,
    /// Divide the bar into this many blocks, 0 for none.
    segments: u16 = 0,
    /// End the bar within a cell.
    smooth: bool = false,
    /// Styles for the filled part from a ratio on, in rising order.
    thresholds: []const Threshold = &.{},
    /// When the progress is unknown: a block moves to and fro. Count this
    /// up on every tick.
    indeterminate: ?usize = null,

    pub fn render(self: Gauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const horizontal = self.direction == .horizontal;
        // A horizontal bar is one row high, a vertical one as wide as it can.
        const bar: Rect = if (horizontal) .init(area.x, area.y + area.height / 2, area.width, 1) else area;
        const length = if (horizontal) bar.width else bar.height;
        const fill_style = levelStyle(self.thresholds, self.ratio) orelse self.filled_style;
        const range = self.filledRange(length, buf.reduced_motion);

        for (0..length) |cell| {
            const i: u16 = @intCast(cell);
            const at: Rect = if (horizontal) .init(bar.x + i, bar.y, 1, 1) else .init(bar.x, bar.bottom() - 1 - i, bar.width, 1);
            const is_filled = i >= range[0] and i < range[1] and !self.isGap(i, length);
            buf.fill(at, if (is_filled) self.filled_symbol else " ", if (is_filled) fill_style else self.style);
        }
        if (self.smooth and self.segments == 0 and self.indeterminate == null) {
            const eighths: u32 = @intFromFloat(@round(clamp(self.ratio) * @as(f32, @floatFromInt(@as(u32, length) * 8))));
            const st: Style = .{ .fg = self.visibleColor(fill_style), .bg = self.style.bg };
            if (horizontal) {
                bars.draw(buf, bar, .right, eighths / 8 * 8, eighths, st);
            } else for (0..bar.width) |x| {
                bars.draw(buf, .init(bar.x + @as(u16, @intCast(x)), bar.y, 1, bar.height), .up, eighths / 8 * 8, eighths, st);
            }
        }

        const shown = text.truncate(self.label, bar.width);
        // The label keeps the style of the cells it sits on, so it stays
        // legible across the fill boundary.
        const y = bar.y + bar.height / 2;
        var x = bar.x + (bar.width - text.width(shown)) / 2;
        var it = text.graphemes(shown);
        while (it.next()) |c| {
            if (c.width == 0) continue;
            x += buf.setCell(x, y, c.bytes, if (buf.area.contains(.{ .x = x, .y = y })) buf.getCell(x, y).style else .{});
        }
    }

    /// First and last filled cell, from the left or the bottom.
    fn filledRange(self: Gauge, length: u16, still: bool) [2]u16 {
        if (self.indeterminate) |step| return bounce(step, length, still);
        const ratio = clamp(self.ratio);
        if (self.segments > 0 and self.segmentLength(length) > 0) {
            const lit: u32 = @intFromFloat(@round(ratio * @as(f32, @floatFromInt(self.segments))));
            return .{ 0, @intCast(@min(length, lit * (self.segmentLength(length) + 1))) };
        }
        const cells = ratio * @as(f32, @floatFromInt(length));
        return .{ 0, @intFromFloat(if (self.smooth) @floor(cells) else @round(cells)) };
    }

    fn segmentLength(self: Gauge, length: u16) u16 {
        return (length +| 1) / self.segments -| 1;
    }

    /// Whether a cell separates two segments, or is left over at the end.
    fn isGap(self: Gauge, i: u16, length: u16) bool {
        if (self.segments == 0) return false;
        const size = self.segmentLength(length);
        if (size == 0) return false;
        return i % (size + 1) == size or i / (size + 1) >= self.segments;
    }

    /// The color a filled cell shows, for the partly filled one after it.
    fn visibleColor(self: Gauge, st: Style) style_mod.Color {
        if (st.mods.reverse or !std.mem.eql(u8, self.filled_symbol, " ")) return st.fg;
        return st.bg;
    }

    /// Builds a gauge from a count out of a total, guarding divide-by-zero.
    pub fn fromCount(done: usize, total: usize) Gauge {
        if (total == 0) return .{ .ratio = 0 };
        return .{ .ratio = @as(f32, @floatFromInt(done)) / @as(f32, @floatFromInt(total)) };
    }
};

test "gauge fills proportionally" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    const gauge = Gauge{ .ratio = 0.5 };
    gauge.render(buf.area, &buf);

    try std.testing.expect(buf.getCell(4, 0).style.mods.reverse);
    try std.testing.expect(!buf.getCell(5, 0).style.mods.reverse);
}

test "gauge clamps out-of-range ratios" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    (Gauge{ .ratio = 5.0 }).render(buf.area, &buf);
    try std.testing.expect(buf.getCell(3, 0).style.mods.reverse);

    buf.reset();
    (Gauge{ .ratio = -1.0 }).render(buf.area, &buf);
    try std.testing.expect(!buf.getCell(0, 0).style.mods.reverse);
}

test "fromCount handles an empty total" {
    try std.testing.expectEqual(@as(f32, 0), Gauge.fromCount(0, 0).ratio);
    try std.testing.expectEqual(@as(f32, 0.5), Gauge.fromCount(1, 2).ratio);
}

const expectRender = @import("../testing.zig").expectRender;

test "segmented, smooth and vertical gauges" {
    const gpa = std.testing.allocator;
    try expectRender(gpa, 11, 1, Gauge{ .ratio = 0.5, .segments = 4, .filled_symbol = "█" }, "██ ██");
    try expectRender(gpa, 11, 1, Gauge{ .ratio = 1, .segments = 4, .filled_symbol = "█" }, "██ ██ ██ ██");
    try expectRender(gpa, 4, 1, Gauge{ .ratio = 0.375, .smooth = true, .filled_symbol = "█" }, "█▌");
    try expectRender(gpa, 2, 4, Gauge{ .ratio = 0.625, .smooth = true, .direction = .vertical, .filled_symbol = "█" }, "\n▄▄\n██\n██");
    // More segments than cells: a plain bar.
    try expectRender(gpa, 4, 1, Gauge{ .ratio = 0.5, .segments = 9, .filled_symbol = "█" }, "██");
}

test "an unknown progress moves to and fro" {
    var gauge: Gauge = .{ .ratio = 0, .indeterminate = 0, .filled_symbol = "█" };
    try expectRender(std.testing.allocator, 8, 1, gauge, "██");
    gauge.indeterminate = 6;
    try expectRender(std.testing.allocator, 8, 1, gauge, "      ██");
    gauge.indeterminate = 7;
    try expectRender(std.testing.allocator, 8, 1, gauge, "     ██");
    try expectRender(std.testing.allocator, 1, 1, gauge, "█");
}

test "thresholds change the style of the fill" {
    const red = Style.default.withBg(.red);
    const gauge: Gauge = .{ .ratio = 0.9, .thresholds = &.{ .{ .from = 0.5, .style = Style.default.withBg(.yellow) }, .{ .from = 0.8, .style = red } } };
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 10, 1));
    defer buf.deinit();
    gauge.render(buf.area, &buf);
    try std.testing.expect(buf.getCell(0, 0).style.eql(red));
}
