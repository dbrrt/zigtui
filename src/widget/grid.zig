//! `Grid`: rows and columns, giving the area of each cell or span.
//!
//! It draws nothing. Render your widgets into the areas:
//!
//! ```zig
//! const grid: zui.Grid = .{ .columns = &.{ .{ .length = 20 }, .fill }, .rows = &.{ .fill, .{ .length = 3 } } };
//! const at = grid.named(enum { side, main, foot }, frame.area, &.{
//!     &.{ .side, .main },
//!     &.{ .side, .foot },
//! });
//! self.list.render(at.get(.side), frame.buffer);
//! ```

const std = @import("std");
const geometry = @import("../geometry.zig");

const Constraint = geometry.Constraint;
const Rect = geometry.Rect;

pub const Grid = struct {
    columns: []const Constraint,
    rows: []const Constraint,
    column_gap: u16 = 0,
    row_gap: u16 = 0,
    /// Cells neighbours share, for blocks with `join`.
    overlap: u16 = 0,

    pub const Span = struct { columns: usize = 1, rows: usize = 1 };

    /// The area of the cell at `column` and `row`, with `span` cells to the
    /// right and down. Empty when it starts outside the grid.
    pub fn cell(self: Grid, area: Rect, column: usize, row: usize, span: Span) Rect {
        var xs: [geometry.max_slots]Rect = undefined;
        var ys: [geometry.max_slots]Rect = undefined;
        const across = geometry.splitInto(&xs, area, .horizontal, self.columns, .{ .gap = self.column_gap, .overlap = self.overlap });
        const down = geometry.splitInto(&ys, area, .vertical, self.rows, .{ .gap = self.row_gap, .overlap = self.overlap });
        if (column >= across.len or row >= down.len) return .{};
        const right = across[@min(column +| @max(span.columns, 1), across.len) - 1].right();
        const bottom = down[@min(row +| @max(span.rows, 1), down.len) - 1].bottom();
        return .init(across[column].x, down[row].y, right - across[column].x, bottom - down[row].y);
    }

    /// The area of each name in `map`, which has one row per grid row. A
    /// name in several cells covers all of them, and one that is not there
    /// gets an empty area.
    pub fn named(self: Grid, comptime Name: type, area: Rect, map: []const []const Name) std.EnumArray(Name, Rect) {
        var out: std.EnumArray(Name, Rect) = .initFill(.{});
        for (std.enums.values(Name)) |name| {
            var from: ?[2]usize = null;
            var to: [2]usize = .{ 0, 0 };
            for (map, 0..) |line, row| for (line, 0..) |here, column| {
                if (here != name) continue;
                if (from == null) from = .{ column, row };
                from.?[0] = @min(from.?[0], column);
                to = .{ @max(to[0], column), row };
            };
            const start = from orelse continue;
            out.set(name, self.cell(area, start[0], start[1], .{ .columns = to[0] - start[0] + 1, .rows = to[1] - start[1] + 1 }));
        }
        return out;
    }
};

test "cells, spans and gaps" {
    const grid: Grid = .{ .columns = &.{ .{ .length = 4 }, .fill, .fill }, .rows = &.{ .fill, .{ .length = 2 } }, .column_gap = 1 };
    const area: Rect = .init(1, 1, 16, 6);
    try std.testing.expectEqual(Rect.init(1, 1, 4, 4), grid.cell(area, 0, 0, .{}));
    try std.testing.expectEqual(Rect.init(6, 5, 11, 2), grid.cell(area, 1, 1, .{ .columns = 9 }));
    try std.testing.expect(grid.cell(area, 3, 0, .{}).isEmpty());
    try std.testing.expect(grid.cell(.{}, 0, 0, .{}).isEmpty());
}

test "named areas cover their cells" {
    const grid: Grid = .{ .columns = &.{ .{ .length = 3 }, .fill }, .rows = &.{ .{ .length = 1 }, .fill } };
    const at = grid.named(enum { side, head, body, none }, .init(0, 0, 10, 5), &.{ &.{ .side, .head }, &.{ .side, .body } });
    try std.testing.expectEqual(Rect.init(0, 0, 3, 5), at.get(.side));
    try std.testing.expectEqual(Rect.init(3, 1, 7, 4), at.get(.body));
    try std.testing.expect(at.get(.none).isEmpty());
}
