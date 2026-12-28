# Grid

`Grid`: rows and columns, giving the area of each cell or span.

It draws nothing. Render your widgets into the areas:

```zig
const grid: zui.Grid = .{ .columns = &.{ .{ .length = 20 }, .fill }, .rows = &.{ .fill, .{ .length = 3 } } };
const at = grid.named(enum { side, main, foot }, frame.area, &.{
    &.{ .side, .main },
    &.{ .side, .foot },
});
self.list.render(at.get(.side), frame.buffer);
```

![Grid](../screenshots/grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGrid(s: *Stage) !void {
    const grid: zui.Grid = .{
        .columns = &.{ .{ .length = 9 }, .fill, .fill },
        .rows = &.{ .{ .length = 3 }, .fill },
        .overlap = 1,
    };
    const at = grid.named(enum { side, head, a, b }, s.area, &.{ &.{ .side, .head, .head }, &.{ .side, .a, .b } });
    for ([_]Rect{ at.get(.side), at.get(.head), at.get(.a), at.get(.b) }, [_][]const u8{ "side", "head", "a", "b" }) |area, name| {
        const block: zui.Block = .{ .borders = .rounded, .join = true };
        block.render(area, s.buf);
        _ = try s.on(block.innerArea(area), zui.Paragraph{ .content = name, .alignment = .center });
    }
}
```

## Reference

From [`src/widget/grid.zig`](../../src/widget/grid.zig).

```zig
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
    pub fn cell(self: Grid, area: Rect, column: usize, row: usize, span: Span) Rect;

    /// The area of each name in `map`, which has one row per grid row. A
    /// name in several cells covers all of them, and one that is not there
    /// gets an empty area.
    pub fn named(self: Grid, comptime Name: type, area: Rect, map: []const []const Name) std.EnumArray(Name, Rect);
};
```
