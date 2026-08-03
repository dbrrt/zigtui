//! `Sparkline`: a compact bar series drawn with block characters.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Nine fill levels, from empty to a full block.
pub const levels = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

pub const Sparkline = struct {
    data: []const u64,
    /// Value mapped to a full-height bar. Defaults to the largest datum.
    max: ?u64 = null,
    style: Style = .{},
    /// Which end the most recent sample sits at. When the series is
    /// longer than the area, the oldest samples are dropped either way.
    direction: enum { left_to_right, right_to_left } = .left_to_right,

    pub fn render(self: Sparkline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.data.len == 0) return;

        // Keep the most recent samples when the series overflows.
        const visible = if (self.data.len > area.width)
            self.data[self.data.len - area.width ..]
        else
            self.data;

        const max = self.resolveMax(visible);
        // Each row is eight sub-levels tall.
        const total_levels: u32 = @as(u32, area.height) * 8;

        for (visible, 0..) |value, i| {
            const col: u16 = switch (self.direction) {
                .left_to_right => area.x + @as(u16, @intCast(i)),
                .right_to_left => area.right() - 1 - @as(u16, @intCast(i)),
            };
            if (col < area.x or col >= area.right()) continue;

            const filled: u32 = @intCast(@min(
                @as(u64, total_levels),
                @as(u64, value) * total_levels / max,
            ));

            var row: u16 = 0;
            while (row < area.height) : (row += 1) {
                // Row 0 is the top, so it is the last to fill.
                const from_bottom = area.height - 1 - row;
                const consumed = @as(u32, from_bottom) * 8;
                const level = std.math.clamp(
                    @as(i64, filled) - @as(i64, consumed),
                    0,
                    8,
                );
                _ = buf.setCell(col, area.y + row, levels[@intCast(level)], self.style);
            }
        }
    }

    fn resolveMax(self: Sparkline, visible: []const u64) u64 {
        if (self.max) |m| return @max(m, 1);
        var m: u64 = 0;
        for (visible) |v| m = @max(m, v);
        return @max(m, 1);
    }
};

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
