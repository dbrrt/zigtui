//! Rectangles and constraint-based layout, in the spirit of Ratatui.

const std = @import("std");

pub const Position = struct { x: u16, y: u16 };

pub const Size = struct { width: u16, height: u16 };

/// A rectangular area of the terminal. Widgets render into a `Rect`.
pub const Rect = struct {
    x: u16 = 0,
    y: u16 = 0,
    width: u16 = 0,
    height: u16 = 0,

    pub fn init(x: u16, y: u16, width: u16, height: u16) Rect {
        return .{ .x = x, .y = y, .width = width, .height = height };
    }

    pub fn area(self: Rect) u32 {
        return @as(u32, self.width) * @as(u32, self.height);
    }

    pub fn isEmpty(self: Rect) bool {
        return self.width == 0 or self.height == 0;
    }

    pub fn right(self: Rect) u16 {
        return self.x + self.width;
    }

    pub fn bottom(self: Rect) u16 {
        return self.y + self.height;
    }

    pub fn contains(self: Rect, pos: Position) bool {
        return pos.x >= self.x and pos.x < self.right() and
            pos.y >= self.y and pos.y < self.bottom();
    }

    /// Returns this rect shrunk by a margin on every side.
    pub fn inner(self: Rect, margin: Margin) Rect {
        const h2 = @as(u16, margin.horizontal) * 2;
        const v2 = @as(u16, margin.vertical) * 2;
        if (self.width <= h2 or self.height <= v2) return .{ .x = self.x, .y = self.y };
        return .{
            .x = self.x + margin.horizontal,
            .y = self.y + margin.vertical,
            .width = self.width - h2,
            .height = self.height - v2,
        };
    }

    pub fn intersection(a: Rect, b: Rect) Rect {
        const x1 = @max(a.x, b.x);
        const y1 = @max(a.y, b.y);
        const x2 = @min(a.right(), b.right());
        const y2 = @min(a.bottom(), b.bottom());
        if (x2 <= x1 or y2 <= y1) return .{};
        return .{ .x = x1, .y = y1, .width = x2 - x1, .height = y2 - y1 };
    }
};

/// A rectangle of the given size centered inside `outer`, clamped to it.
/// Use this to place popups and dialogs.
pub fn centered(outer: Rect, width: u16, height: u16) Rect {
    const w = @min(width, outer.width);
    const h = @min(height, outer.height);
    return .{
        .x = outer.x + (outer.width - w) / 2,
        .y = outer.y + (outer.height - h) / 2,
        .width = w,
        .height = h,
    };
}

/// Like `centered`, but sized as a percentage of `outer` (0-100).
pub fn centeredPercent(outer: Rect, width_pct: u8, height_pct: u8) Rect {
    return centered(
        outer,
        @intCast(@as(u32, outer.width) * @min(width_pct, 100) / 100),
        @intCast(@as(u32, outer.height) * @min(height_pct, 100) / 100),
    );
}

pub const Margin = struct {
    horizontal: u16 = 0,
    vertical: u16 = 0,

    pub fn uniform(n: u16) Margin {
        return .{ .horizontal = n, .vertical = n };
    }
};

pub const Direction = enum { horizontal, vertical };

/// How much space a layout slot should receive.
pub const Constraint = union(enum) {
    /// Exactly this many cells.
    length: u16,
    /// This percentage of the available space (0-100).
    percentage: u8,
    /// At least this many cells.
    min: u16,
    /// Whatever space is left over; distributed evenly among `fill` slots.
    fill,
};

/// Splits `target` into one sub-rect per constraint, along `direction`.
/// The caller owns the returned slice.
pub fn split(
    allocator: std.mem.Allocator,
    target: Rect,
    direction: Direction,
    constraints: []const Constraint,
) ![]Rect {
    const rects = try allocator.alloc(Rect, constraints.len);
    errdefer allocator.free(rects);

    const total: u16 = switch (direction) {
        .horizontal => target.width,
        .vertical => target.height,
    };

    const sizes = try allocator.alloc(u16, constraints.len);
    defer allocator.free(sizes);

    // First pass: satisfy fixed constraints, count fills.
    var used: u32 = 0;
    var fill_count: u32 = 0;
    for (constraints, 0..) |c, i| {
        sizes[i] = switch (c) {
            .length => |n| n,
            .percentage => |p| @intCast(@as(u32, total) * @min(p, 100) / 100),
            .min => |n| n,
            .fill => blk: {
                fill_count += 1;
                break :blk 0;
            },
        };
        used += sizes[i];
    }

    // Second pass: distribute leftover space among fills (then among mins).
    if (used < total) {
        var leftover: u16 = @intCast(total - used);
        if (fill_count > 0) {
            const each: u16 = @intCast(leftover / fill_count);
            var extra: u16 = @intCast(leftover % fill_count);
            for (constraints, 0..) |c, i| {
                if (c == .fill) {
                    sizes[i] = each + @intFromBool(extra > 0);
                    extra -|= 1;
                }
            }
        } else {
            // Grow the last `min` slot, or the last slot overall.
            var grow_idx: usize = constraints.len - 1;
            for (constraints, 0..) |c, i| {
                if (c == .min) grow_idx = i;
            }
            sizes[grow_idx] += leftover;
            leftover = 0;
        }
    } else if (used > total) {
        // Overflow: clip slots from the end until we fit.
        var excess: u32 = used - total;
        var i: usize = constraints.len;
        while (i > 0 and excess > 0) {
            i -= 1;
            const cut: u16 = @intCast(@min(excess, sizes[i]));
            sizes[i] -= cut;
            excess -= cut;
        }
    }

    // Materialize rects.
    var offset: u16 = switch (direction) {
        .horizontal => target.x,
        .vertical => target.y,
    };
    for (sizes, 0..) |size, i| {
        rects[i] = switch (direction) {
            .horizontal => .{ .x = offset, .y = target.y, .width = size, .height = target.height },
            .vertical => .{ .x = target.x, .y = offset, .width = target.width, .height = size },
        };
        offset += size;
    }
    return rects;
}

test "split vertical with fill" {
    const target = Rect.init(0, 0, 80, 24);
    const rects = try split(std.testing.allocator, target, .vertical, &.{
        .{ .length = 3 },
        .fill,
        .{ .length = 1 },
    });
    defer std.testing.allocator.free(rects);

    try std.testing.expectEqual(Rect.init(0, 0, 80, 3), rects[0]);
    try std.testing.expectEqual(Rect.init(0, 3, 80, 20), rects[1]);
    try std.testing.expectEqual(Rect.init(0, 23, 80, 1), rects[2]);
}

test "split horizontal percentages" {
    const target = Rect.init(0, 0, 100, 10);
    const rects = try split(std.testing.allocator, target, .horizontal, &.{
        .{ .percentage = 30 },
        .{ .percentage = 70 },
    });
    defer std.testing.allocator.free(rects);

    try std.testing.expectEqual(@as(u16, 30), rects[0].width);
    try std.testing.expectEqual(@as(u16, 70), rects[1].width);
}

test "centered places a rect in the middle" {
    const outer = Rect.init(0, 0, 20, 10);
    try std.testing.expectEqual(Rect.init(5, 3, 10, 4), centered(outer, 10, 4));
    // Oversized requests are clamped to the outer rect.
    try std.testing.expectEqual(outer, centered(outer, 999, 999));
}

test "centeredPercent sizes relative to the outer rect" {
    const outer = Rect.init(0, 0, 20, 10);
    try std.testing.expectEqual(Rect.init(5, 3, 10, 4), centeredPercent(outer, 50, 40));
}

test "inner respects margin" {
    const r = Rect.init(0, 0, 10, 10).inner(.uniform(1));
    try std.testing.expectEqual(Rect.init(1, 1, 8, 8), r);
}
