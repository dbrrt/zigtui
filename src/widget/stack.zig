//! `Stack`: places children of known size in a row or a column.
//!
//! It draws nothing. Tell it the sizes, and render into the areas it
//! returns. To divide an area by rules instead, use `areas` or `Grid`.

const std = @import("std");
const geometry = @import("../geometry.zig");

const Rect = geometry.Rect;
const Size = geometry.Size;

pub const Stack = struct {
    direction: geometry.Direction = .horizontal,
    /// Blank cells between children, and between lines when wrapping.
    gap: u16 = 0,
    line_gap: u16 = 0,
    /// Go on in the next row or column when one is full.
    wrap: bool = false,
    /// Where the children go along the direction.
    justify: enum { start, center, end, between } = .start,
    /// Where each goes across it. `stretch` makes them as thick as the line.
    alignment: enum { start, center, end, stretch } = .start,

    /// The area of each child, in `out`. A child that does not fit is cut,
    /// or empty.
    pub fn place(self: Stack, out: []Rect, area: Rect, sizes: []const Size) []Rect {
        const n = @min(out.len, sizes.len);
        const across = self.direction == .horizontal;
        const length = if (across) area.width else area.height;
        const depth = if (across) area.height else area.width;

        var first: usize = 0;
        var line_at: u16 = 0;
        while (first < n) {
            // As many as fit on this line, and at least one.
            var end = first;
            var used: u16 = 0;
            var thick: u16 = 0;
            while (end < n) : (end += 1) {
                const more = main(across, sizes[end]) +| if (end > first) self.gap else 0;
                if (self.wrap and end > first and used +| more > length) break;
                used +|= more;
                thick = @max(thick, if (across) sizes[end].height else sizes[end].width);
            }
            if (!self.wrap) thick = depth;
            thick = @min(thick, depth -| line_at);

            const free = length -| used;
            var at: u16 = switch (self.justify) {
                .start, .between => 0,
                .center => free / 2,
                .end => free,
            };
            const count: u16 = std.math.lossyCast(u16, end - first);
            for (first..end, 0..) |i, k| {
                const size = @min(main(across, sizes[i]), length -| at);
                const own = @min(if (across) sizes[i].height else sizes[i].width, thick);
                const side = if (self.alignment == .stretch) thick else own;
                const shift = switch (self.alignment) {
                    .start, .stretch => 0,
                    .center => (thick - side) / 2,
                    .end => thick - side,
                };
                const from = @min(at, length);
                const down = line_at + shift;
                out[i] = if (side == 0 or size == 0)
                    .{}
                else if (across)
                    .init(area.x + from, area.y + down, size, side)
                else
                    .init(area.x + down, area.y + from, side, size);
                at +|= size +| self.gap;
                // Spread what is left, one more cell in the first gaps.
                if (self.justify == .between and count > 1)
                    at +|= free / (count - 1) + @intFromBool(k < free % (count - 1));
            }
            first = end;
            line_at = @min(depth, line_at +| thick +| self.line_gap);
        }
        return out[0..n];
    }

    fn main(across: bool, size: Size) u16 {
        return if (across) size.width else size.height;
    }
};

test "a row can be justified and aligned" {
    const sizes = [_]Size{ .{ .width = 2, .height = 1 }, .{ .width = 3, .height = 2 }, .{ .width = 1, .height = 1 } };
    var out: [3]Rect = undefined;
    const area: Rect = .init(1, 1, 10, 3);
    var stack: Stack = .{ .gap = 1 };
    try std.testing.expectEqualSlices(Rect, &.{ .init(1, 1, 2, 1), .init(4, 1, 3, 2), .init(8, 1, 1, 1) }, stack.place(&out, area, &sizes));
    stack.justify = .end;
    stack.alignment = .end;
    try std.testing.expectEqualSlices(Rect, &.{ .init(3, 3, 2, 1), .init(6, 2, 3, 2), .init(10, 3, 1, 1) }, stack.place(&out, area, &sizes));
    stack.justify = .between;
    stack.alignment = .stretch;
    try std.testing.expectEqualSlices(Rect, &.{ .init(1, 1, 2, 3), .init(5, 1, 3, 3), .init(10, 1, 1, 3) }, stack.place(&out, area, &sizes));
}

test "wrapping starts new lines and cuts what is left over" {
    const sizes = [_]Size{ .{ .width = 4, .height = 1 }, .{ .width = 4, .height = 2 }, .{ .width = 9, .height = 1 }, .{ .width = 1, .height = 5 } };
    var out: [4]Rect = undefined;
    const stack: Stack = .{ .gap = 1, .wrap = true };
    const got = stack.place(&out, .init(0, 0, 9, 4), &sizes);
    try std.testing.expectEqual(Rect.init(5, 0, 4, 2), got[1]);
    try std.testing.expectEqual(Rect.init(0, 2, 9, 1), got[2]);
    try std.testing.expectEqual(Rect.init(0, 3, 1, 1), got[3]);
    for (stack.place(&out, .{}, &sizes)) |rect| try std.testing.expect(rect.isEmpty());
}
