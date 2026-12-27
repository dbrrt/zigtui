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
    /// This fraction of the available space.
    ratio: Ratio,
    /// At least this many cells.
    min: u16,
    /// An even share of the leftover space, up to this many cells.
    max: u16,
    /// Whatever space is left over; distributed evenly among `fill` slots.
    fill,
    /// Like `fill`, but takes this many shares instead of one.
    weight: u16,

    pub const Ratio = struct { num: u16, den: u16 };

    /// Shares of the leftover space, 0 for a slot of fixed size.
    fn shares(self: Constraint) u32 {
        return switch (self) {
            .fill, .max => 1,
            .weight => |w| w,
            else => 0,
        };
    }
};

pub const SplitOptions = struct {
    /// Blank cells between neighbouring slots.
    gap: u16 = 0,
    /// Cells that neighbouring slots share, such as the border between two
    /// blocks with `join`. Used instead of `gap`.
    overlap: u16 = 0,
};

/// Marks a flexible slot in `solve` that has no size yet.
const unsized = std.math.maxInt(u16);

/// Resolves constraints into sizes that add up to at most `total`.
/// `stretch` hands space nobody asked for to the last `min` slot, or to
/// the last slot when there is no `max` either.
pub fn solve(sizes: []u16, total: u16, constraints: []const Constraint, stretch: bool) void {
    std.debug.assert(sizes.len == constraints.len);
    if (sizes.len == 0) return;

    // First pass: satisfy fixed constraints.
    var used: u32 = 0;
    for (constraints, sizes) |c, *size| {
        size.* = switch (c) {
            .length, .min => |n| n,
            .percentage => |p| @intCast(@as(u32, total) * @min(p, 100) / 100),
            .ratio => |r| if (r.den == 0) 0 else @intCast(@min(total, @as(u32, total) * r.num / r.den)),
            .fill, .max, .weight => unsized,
        };
        if (c.shares() == 0) {
            if (c == .weight) size.* = 0;
            used += size.*;
        }
    }

    if (used > total) {
        // Overflow: clip slots from the end until the rest fits.
        var excess = used - total;
        var i = sizes.len;
        while (i > 0) {
            i -= 1;
            if (constraints[i].shares() > 0) {
                sizes[i] = 0;
                continue;
            }
            const cut: u16 = @intCast(@min(excess, sizes[i]));
            sizes[i] -= cut;
            excess -= cut;
        }
        return;
    }

    // Second pass: settle every `max` whose share would exceed it. Each
    // one that settles leaves more for the others, so repeat.
    var leftover = total - used;
    var shares: u32 = 0;
    for (constraints) |c| shares += c.shares();
    var settled = true;
    while (settled and shares > 0) {
        settled = false;
        for (constraints, sizes) |c, *size| {
            if (c != .max or size.* != unsized) continue;
            const cap = @min(c.max, unsized - 1);
            if (cap > leftover / shares) continue;
            size.* = cap;
            leftover -= cap;
            shares -= 1;
            settled = true;
            if (shares == 0) break;
        }
    }

    if (shares > 0) {
        // Third pass: share out the rest, spreading the remainder from
        // the first slot on.
        var given: u32 = 0;
        for (constraints, sizes) |c, *size| {
            if (c.shares() == 0 or size.* != unsized) continue;
            size.* = @intCast(@as(u64, leftover) * c.shares() / shares);
            given += size.*;
        }
        var extra = leftover - given;
        for (constraints, sizes) |c, *size| {
            if (extra == 0) break;
            if (c.shares() == 0 or (c == .max and size.* >= c.max)) continue;
            size.* += 1;
            extra -= 1;
        }
    } else if (stretch and leftover > 0) {
        var grow: ?usize = sizes.len - 1;
        for (constraints) |c| {
            if (c == .max) grow = null;
        }
        for (constraints, 0..) |c, i| {
            if (c == .min) grow = i;
        }
        if (grow) |i| sizes[i] += @intCast(leftover);
    }
}

/// Splits `target` into one sub-rect per constraint, along `direction`,
/// written to `out`. Needs no allocator. Constraints past the end of `out`
/// are ignored. Returns the part of `out` that was filled.
pub fn splitInto(
    out: []Rect,
    target: Rect,
    direction: Direction,
    constraints: []const Constraint,
    options: SplitOptions,
) []Rect {
    const n = @min(out.len, constraints.len);
    if (n == 0) return out[0..0];
    const total, const start = switch (direction) {
        .horizontal => .{ target.width, target.x },
        .vertical => .{ target.height, target.y },
    };
    const gaps = std.math.cast(u16, @as(u64, options.gap) * (n - 1)) orelse std.math.maxInt(u16);

    // Sizes live on the stack, hence the limit.
    var sizes: [max_slots]u16 = undefined;
    const solved = @min(n, max_slots);
    const shared = std.math.lossyCast(u16, @as(u64, options.overlap) * (n - 1));
    const gap = if (options.overlap > 0) 0 else options.gap;
    solve(sizes[0..solved], if (shared > 0) total +| shared else total -| gaps, constraints[0..solved], true);

    const end = start +| total;
    var at = start;
    for (out[0..n], 0..) |*rect, i| {
        const size = if (i < solved) @min(sizes[i], end - at) else 0;
        rect.* = switch (direction) {
            .horizontal => .init(at, target.y, size, target.height),
            .vertical => .init(target.x, at, target.width, size),
        };
        at = @min(end, at +| size +| gap);
        if (size >= options.overlap) at = @max(start, at -| options.overlap);
    }
    return out[0..n];
}

/// Slots `splitInto` can size. Any further ones come out empty.
pub const max_slots = 256;

/// Like `splitInto`, returning an array: one rect per constraint.
///
/// ```zig
/// const rows = zui.areas(3, frame.area, .vertical, .{ .{ .length = 1 }, .fill, .{ .length = 1 } }, .{});
/// ```
pub fn areas(
    comptime n: usize,
    target: Rect,
    direction: Direction,
    constraints: [n]Constraint,
    options: SplitOptions,
) [n]Rect {
    comptime std.debug.assert(n <= max_slots);
    var out: [n]Rect = undefined;
    _ = splitInto(&out, target, direction, &constraints, options);
    return out;
}

/// Splits `target` into one sub-rect per constraint, along `direction`.
/// The caller owns the returned slice. `areas` and `splitInto` do the same
/// without an allocator.
pub fn split(
    allocator: std.mem.Allocator,
    target: Rect,
    direction: Direction,
    constraints: []const Constraint,
) ![]Rect {
    const rects = try allocator.alloc(Rect, constraints.len);
    return splitInto(rects, target, direction, constraints, .{});
}

fn expectSizes(expected: []const u16, total: u16, constraints: []const Constraint) !void {
    var sizes: [8]u16 = undefined;
    solve(sizes[0..constraints.len], total, constraints, true);
    try std.testing.expectEqualSlices(u16, expected, sizes[0..constraints.len]);
}

test "max, ratio and weight" {
    try expectSizes(&.{ 10, 45, 45 }, 100, &.{ .{ .max = 10 }, .fill, .fill });
    // Under the cap it is an ordinary share.
    try expectSizes(&.{ 5, 5 }, 10, &.{ .{ .max = 8 }, .fill });
    // One settling pushes the next over its cap.
    try expectSizes(&.{ 2, 11, 27 }, 40, &.{ .{ .max = 2 }, .{ .max = 11 }, .fill });
    // Nobody else wants the rest, so it stays blank.
    try expectSizes(&.{ 3, 4 }, 20, &.{ .{ .length = 3 }, .{ .max = 4 } });
    try expectSizes(&.{ 25, 75 }, 100, &.{ .{ .ratio = .{ .num = 1, .den = 4 } }, .fill });
    try expectSizes(&.{ 0, 100 }, 100, &.{ .{ .ratio = .{ .num = 1, .den = 0 } }, .fill });
    try expectSizes(&.{ 60, 30, 10 }, 100, &.{ .{ .weight = 2 }, .fill, .{ .length = 10 } });
    try expectSizes(&.{ 0, 9 }, 9, &.{ .{ .weight = 0 }, .fill });
}

test "sizes never exceed the total and fills use all of it" {
    var prng = std.Random.DefaultPrng.init(1);
    const random = prng.random();
    for (0..5000) |_| {
        var constraints: [8]Constraint = undefined;
        const n = random.uintAtMost(usize, 8);
        var flexible = false;
        for (constraints[0..n]) |*c| {
            const v = random.int(u16) >> random.int(u4);
            c.* = switch (random.uintLessThan(u8, 7)) {
                0 => .{ .length = v },
                1 => .{ .percentage = random.int(u8) },
                2 => .{ .ratio = .{ .num = v, .den = random.int(u16) } },
                3 => .{ .min = v },
                4 => .{ .max = v },
                5 => .fill,
                else => .{ .weight = v },
            };
            if (c.* == .fill) flexible = true;
        }
        const total = random.int(u16) >> random.int(u4);
        var sizes: [8]u16 = undefined;
        solve(sizes[0..n], total, constraints[0..n], random.boolean());
        var sum: u32 = 0;
        for (constraints[0..n], sizes[0..n]) |c, size| {
            sum += size;
            if (c == .max) try std.testing.expect(size <= c.max);
        }
        try std.testing.expect(sum <= total);
        if (flexible) try std.testing.expectEqual(@as(u32, total), sum);
    }
}

test "gaps sit between slots and never push one outside" {
    const rects = areas(3, .init(2, 1, 11, 4), .horizontal, .{ .fill, .fill, .fill }, .{ .gap = 1 });
    try std.testing.expectEqual(Rect.init(2, 1, 3, 4), rects[0]);
    try std.testing.expectEqual(Rect.init(6, 1, 3, 4), rects[1]);
    try std.testing.expectEqual(Rect.init(10, 1, 3, 4), rects[2]);

    for (areas(3, .init(5, 0, 2, 1), .horizontal, @splat(.fill), .{ .gap = 9 })) |r| {
        try std.testing.expect(r.x >= 5 and r.right() <= 7);
    }
}

test "splitting into nothing" {
    const none = try split(std.testing.allocator, .init(0, 0, 9, 9), .vertical, &.{});
    defer std.testing.allocator.free(none);
    try std.testing.expectEqual(0, none.len);
    // A short `out` limits the slots.
    var one: [1]Rect = undefined;
    const got = splitInto(&one, .init(0, 0, 9, 9), .vertical, &.{ .fill, .fill }, .{});
    try std.testing.expectEqual(1, got.len);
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

test "overlapping slots share their edges" {
    const cols = areas(3, .init(2, 0, 10, 1), .horizontal, .{ .fill, .fill, .fill }, .{ .overlap = 1 });
    try std.testing.expectEqual(Rect.init(2, 0, 4, 1), cols[0]);
    try std.testing.expectEqual(Rect.init(5, 0, 4, 1), cols[1]);
    try std.testing.expectEqual(Rect.init(8, 0, 4, 1), cols[2]);
}
