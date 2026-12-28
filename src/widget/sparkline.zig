//! `Sparkline`: a compact bar series drawn with block characters.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Nine fill levels, from empty to a full block.
pub const levels = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

pub const Sparkline = struct {
    data: []const u64 = &.{},
    /// Used instead of `data` when not empty. Values below zero hang down
    /// from a line between the two.
    values: []const f64 = &.{},
    /// Value mapped to a full-height bar. Defaults to the largest datum.
    max: ?u64 = null,
    style: Style = .{},
    /// Styles for bars from a value on, in rising order.
    thresholds: []const Threshold = &.{},
    /// Which end the most recent sample sits at. When the series is
    /// longer than the area, the oldest samples are dropped either way.
    direction: enum { left_to_right, right_to_left } = .left_to_right,

    pub const Threshold = struct { from: f64, style: Style };

    fn at(self: Sparkline, i: usize) f64 {
        const value = if (self.values.len > 0) self.values[i] else @as(f64, @floatFromInt(self.data[i]));
        return if (std.math.isFinite(value)) value else 0;
    }

    pub fn render(self: Sparkline, area: Rect, buf: *Buffer) void {
        const len = if (self.values.len > 0) self.values.len else self.data.len;
        if (area.isEmpty() or len == 0) return;

        // Keep the most recent samples when the series overflows.
        const first = len -| area.width;
        var hi: f64 = 0;
        var lo: f64 = 0;
        for (first..len) |i| {
            hi = @max(hi, self.at(i));
            lo = @min(lo, self.at(i));
        }
        if (self.max) |max| hi = @floatFromInt(max);
        if (hi <= 0 and lo >= 0) hi = 1;

        // The zero line sits between two rows, with at least one on each
        // side that has values.
        const rows: f64 = @floatFromInt(area.height);
        // Scaled first, since `hi - lo` can be more than a float holds.
        const scale = @max(hi, -lo);
        var below: u16 = @intFromFloat(@round(rows * (-lo / scale) / (hi / scale - lo / scale)));
        if (lo < 0 and area.height > 1) below = std.math.clamp(below, 1, area.height - @intFromBool(hi > 0));
        const zero = @as(u32, below) * 8;
        const above = @as(u32, area.height - below) * 8;

        for (first..len, 0..) |i, n| {
            const offset: u16 = @intCast(n);
            const x = if (self.direction == .left_to_right) area.x + offset else area.right() - 1 - offset;
            const value = self.at(i);
            var st = self.style;
            for (self.thresholds) |threshold| {
                if (value >= threshold.from) st = threshold.style;
            }
            const lane: Rect = .init(x, area.y, 1, area.height);
            buf.fill(lane, " ", self.style);
            if (value >= 0) {
                bars.draw(buf, lane, .up, zero, zero + part(value, hi, above), st);
            } else {
                bars.draw(buf, lane, .up, zero - part(value, lo, zero), zero, st);
            }
        }
    }

    fn part(value: f64, whole: f64, length: u32) u32 {
        if (whole == 0) return 0;
        return @intFromFloat(std.math.clamp(value / whole, 0, 1) * @as(f64, @floatFromInt(length)));
    }
};

/// The last `capacity` samples of a series, in order and in one slice:
///
/// ```zig
/// self.load.push(value);
/// (zui.Sparkline{ .values = self.load.slice() }).render(area, buf);
/// ```
pub fn Samples(comptime T: type, comptime capacity: usize) type {
    return struct {
        const Self = @This();

        /// Every sample is stored twice, `capacity` apart, so the last ones
        /// are always next to each other somewhere.
        items: [capacity * 2]T = undefined,
        at: usize = 0,
        len: usize = 0,

        pub fn push(self: *Self, sample: T) void {
            self.items[self.at] = sample;
            self.items[self.at + capacity] = sample;
            self.at = (self.at + 1) % capacity;
            self.len = @min(self.len + 1, capacity);
        }

        pub fn slice(self: *const Self) []const T {
            const end = self.at + capacity;
            return self.items[end - self.len .. end];
        }

        pub fn last(self: *const Self) ?T {
            return if (self.len == 0) null else self.slice()[self.len - 1];
        }
    };
}

const testing = std.testing;

fn rowString(buf: *const Buffer, y: u16, out: []u8) []const u8 {
    var len: usize = 0;
    var x: u16 = 0;
    while (x < buf.area.width) : (x += 1) {
        const bytes = buf.getCell(x, y).bytes();
        @memcpy(out[len..][0..bytes.len], bytes);
        len += bytes.len;
    }
    return out[0..len];
}

test "sparkline scales to the largest value" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 3, 1));
    defer buf.deinit();

    (Sparkline{ .data = &.{ 0, 4, 8 } }).render(buf.area, &buf);

    var out: [64]u8 = undefined;
    // 0 is empty, 8 is a full block, 4 lands halfway.
    try testing.expectEqualStrings(" ▄█", rowString(&buf, 0, &out));
}

test "an explicit max rescales the bars" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 2, 1));
    defer buf.deinit();

    (Sparkline{ .data = &.{ 8, 16 }, .max = 16 }).render(buf.area, &buf);

    var out: [64]u8 = undefined;
    try testing.expectEqualStrings("▄█", rowString(&buf, 0, &out));
}

test "values above max are clamped to a full bar" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 1));
    defer buf.deinit();

    (Sparkline{ .data = &.{100}, .max = 10 }).render(buf.area, &buf);
    try testing.expectEqualStrings("█", buf.getCell(0, 0).bytes());
}

test "a long series keeps its most recent samples" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 2, 1));
    defer buf.deinit();

    (Sparkline{ .data = &.{ 8, 8, 0, 8 }, .max = 8 }).render(buf.area, &buf);

    var out: [64]u8 = undefined;
    // The last two samples are 0 then 8.
    try testing.expectEqualStrings(" █", rowString(&buf, 0, &out));
}

test "right_to_left puts the newest sample on the right edge" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 3, 1));
    defer buf.deinit();

    (Sparkline{ .data = &.{ 0, 8 }, .max = 8, .direction = .right_to_left })
        .render(buf.area, &buf);

    // Sample 0 is drawn at the right edge, sample 1 just inside it.
    try testing.expectEqualStrings(" ", buf.getCell(2, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(1, 0).bytes());
}

test "multi-row sparklines stack fill levels" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 2));
    defer buf.deinit();

    // Half of a two-row area is one full block on the bottom row.
    (Sparkline{ .data = &.{8}, .max = 16 }).render(buf.area, &buf);
    try testing.expectEqualStrings(" ", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("█", buf.getCell(0, 1).bytes());
}

test "empty data renders nothing" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 3, 1));
    defer buf.deinit();
    (Sparkline{ .data = &.{} }).render(buf.area, &buf);
    try testing.expectEqualStrings(" ", buf.getCell(0, 0).bytes());
}

test "values below zero hang from the line between" {
    const expectRender = @import("../testing.zig").expectRender;
    try expectRender(std.testing.allocator, 3, 2, Sparkline{ .values = &.{ 2, -2, 1 } }, "█ ▄\n █");
    try expectRender(std.testing.allocator, 2, 2, Sparkline{ .values = &.{ -1, -2 } }, "██\n █");
    try expectRender(std.testing.allocator, 2, 1, Sparkline{ .values = &.{ std.math.nan(f64), 0 } }, "");
    try expectRender(std.testing.allocator, 1, 1, Sparkline{ .data = &.{std.math.maxInt(u64)} }, "█");
}

test "samples keep the newest in order" {
    var samples: Samples(u8, 3) = .{};
    try std.testing.expectEqual(null, samples.last());
    for ([_]u8{ 1, 2, 3, 4, 5 }) |n| samples.push(n);
    try std.testing.expectEqualSlices(u8, &.{ 3, 4, 5 }, samples.slice());
    try std.testing.expectEqual(5, samples.last());
}
