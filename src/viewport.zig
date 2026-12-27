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

    /// The row drawn at `pos`, or null when there is none. `area` holds the
    /// rows only, without any header.
    pub fn rowAt(self: Viewport, area: Rect, pos: Position) ?usize {
        if (!area.contains(pos)) return null;
        const row = self.offset +| (pos.y - area.y);
        return if (row < self.total) row else null;
    }
};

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
