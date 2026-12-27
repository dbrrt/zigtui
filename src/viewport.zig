//! `Viewport`: the arithmetic of a window over a longer list of rows.
//!
//! Scrolling widgets keep their own `offset` and cursor fields. They build
//! one of these to work out where those should go.

const std = @import("std");
const event_mod = @import("event.zig");
const geometry = @import("geometry.zig");

const Key = event_mod.Key;
const Position = geometry.Position;
const Rect = geometry.Rect;

pub const Viewport = struct {
    /// Rows of content.
    total: usize,
    /// Rows on screen.
    height: u16,
    /// First visible row.
    offset: usize = 0,

    /// A step of the cursor through the rows.
    pub const Move = enum {
        up,
        down,
        page_up,
        page_down,
        first,
        last,

        /// The move an arrow, paging, Home or End key stands for.
        pub fn fromKey(key: Key) ?Move {
            if (key.mods.ctrl or key.mods.alt) return null;
            return switch (key.code) {
                .up => .up,
                .down => .down,
                .page_up => .page_up,
                .page_down => .page_down,
                .home => .first,
                .end => .last,
                else => null,
            };
        }
    };

    /// The largest offset that still fills the window.
    pub fn maxOffset(self: Viewport) usize {
        return self.total -| self.height;
    }

    /// The offset nearest to the current one that shows `row`.
    pub fn reveal(self: Viewport, row: usize) usize {
        if (self.height == 0) return self.offset;
        if (row < self.offset) return row;
        if (row - self.offset >= self.height) return row - self.height + 1;
        return self.offset;
    }

    /// Where `move` takes a cursor at `row`. Stops at both ends.
    pub fn moved(self: Viewport, row: usize, move: Move) usize {
        if (self.total == 0) return 0;
        const page = @max(self.height, 1);
        const to = switch (move) {
            .up => row -| 1,
            .down => row +| 1,
            .page_up => row -| page,
            .page_down => row +| page,
            .first => 0,
            .last => self.total,
        };
        return @min(to, self.total - 1);
    }

    /// Where `move` takes the offset itself, for widgets without a cursor.
    pub fn scrolled(self: Viewport, move: Move) usize {
        return @min(self.moved(@min(self.offset, self.maxOffset()), move), self.maxOffset());
    }

    /// The row drawn at `pos`, or null when there is none. `area` holds the
    /// rows only, without any header.
    pub fn rowAt(self: Viewport, area: Rect, pos: Position) ?usize {
        if (!area.contains(pos)) return null;
        const row = self.offset +| (pos.y - area.y);
        return if (row < self.total) row else null;
    }
};

/// Like `Viewport.reveal`, for rows of different heights. `rows.heightOf(i)`
/// gives them. Only looks at as many rows as fit on screen.
pub fn revealUneven(rows: anytype, row: usize, height: u16, offset: usize) usize {
    if (height == 0 or row < offset) return if (height == 0) offset else row;
    // The first row that can be on top with all of `row` still visible.
    var first = row;
    var used: u32 = rows.heightOf(row);
    while (first > offset) {
        used += rows.heightOf(first - 1);
        if (used > height) break;
        first -= 1;
    }
    return first;
}

/// The row at screen line `line`, for rows of different heights.
pub fn unevenRowAt(rows: anytype, total: usize, offset: usize, line: u16) ?usize {
    var y: u32 = 0;
    var i = offset;
    while (i < total) : (i += 1) {
        y += @max(1, rows.heightOf(i));
        if (line < y) return i;
    }
    return null;
}

/// The largest offset that still fills the window, for rows of different
/// heights.
pub fn unevenMaxOffset(rows: anytype, total: usize, height: u16) usize {
    var used: u32 = 0;
    var i = total;
    while (i > 0) {
        used += @max(1, rows.heightOf(i - 1));
        if (used > height) break;
        i -= 1;
    }
    return @min(i, total -| 1);
}

/// Moves an element of a slice, shifting those in between. For reordering
/// what a widget shows.
pub fn moveItem(comptime T: type, items: []T, from: usize, to: usize) void {
    if (from >= items.len or to >= items.len) return;
    const item = items[from];
    if (from < to) {
        std.mem.copyForwards(T, items[from..to], items[from + 1 .. to + 1]);
    } else {
        std.mem.copyBackwards(T, items[to + 1 .. from + 1], items[to..from]);
    }
    items[to] = item;
}

const testing = std.testing;

test "reveal moves only as far as needed" {
    const v: Viewport = .{ .total = 20, .height = 5, .offset = 6 };
    try testing.expectEqual(6, v.reveal(6));
    try testing.expectEqual(6, v.reveal(10));
    try testing.expectEqual(7, v.reveal(11));
    try testing.expectEqual(2, v.reveal(2));
    try testing.expectEqual(6, (Viewport{ .total = 20, .height = 0, .offset = 6 }).reveal(0));
}

test "moves stop at the ends" {
    const v: Viewport = .{ .total = 12, .height = 5 };
    try testing.expectEqual(0, v.moved(0, .up));
    try testing.expectEqual(11, v.moved(11, .down));
    try testing.expectEqual(8, v.moved(3, .page_down));
    try testing.expectEqual(0, v.moved(3, .page_up));
    try testing.expectEqual(11, v.moved(3, .last));
    // A cursor left past the end by shorter content comes back.
    try testing.expectEqual(11, v.moved(40, .up));
    try testing.expectEqual(0, (Viewport{ .total = 0, .height = 5 }).moved(3, .down));
}

test "rows under the pointer" {
    const v: Viewport = .{ .total = 4, .height = 5, .offset = 1 };
    const area: Rect = .init(2, 3, 6, 5);
    try testing.expectEqual(1, v.rowAt(area, .{ .x = 2, .y = 3 }));
    try testing.expectEqual(3, v.rowAt(area, .{ .x = 7, .y = 5 }));
    try testing.expectEqual(null, v.rowAt(area, .{ .x = 7, .y = 6 }));
    try testing.expectEqual(null, v.rowAt(area, .{ .x = 8, .y = 3 }));
}

test "uneven rows" {
    const Rows = struct {
        heights: []const u16,
        pub fn heightOf(self: @This(), i: usize) u16 {
            return self.heights[i];
        }
    };
    const rows: Rows = .{ .heights = &.{ 1, 3, 2, 1, 4 } };
    try testing.expectEqual(0, revealUneven(rows, 2, 6, 0));
    try testing.expectEqual(2, revealUneven(rows, 3, 5, 0));
    try testing.expectEqual(4, revealUneven(rows, 4, 4, 0));
    // Taller than the window: its top shows.
    try testing.expectEqual(4, revealUneven(rows, 4, 2, 0));
    try testing.expectEqual(1, revealUneven(rows, 1, 5, 3));
    try testing.expectEqual(1, unevenRowAt(rows, 5, 0, 3));
    try testing.expectEqual(null, unevenRowAt(rows, 5, 3, 5));
    try testing.expectEqual(3, unevenMaxOffset(rows, 5, 6));
    try testing.expectEqual(4, unevenMaxOffset(rows, 5, 1));
}

test "moving an item shifts the rest" {
    var items = "abcde".*;
    moveItem(u8, &items, 1, 3);
    try testing.expectEqualStrings("acdbe", &items);
    moveItem(u8, &items, 3, 0);
    try testing.expectEqualStrings("bacde", &items);
    moveItem(u8, &items, 9, 0);
}
