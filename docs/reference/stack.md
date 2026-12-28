# Stack

`Stack`: places children of known size in a row or a column.

It draws nothing. Tell it the sizes, and render into the areas it
returns. To divide an area by rules instead, use `areas` or `Grid`.

![Stack](../screenshots/stack.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStack(s: *Stage) !void {
    const labels = [_][]const u8{ "Ramen", "Pasta", "Tacos", "Pho", "Sushi", "Curry" };
    const sizes = try s.once(@as([labels.len]zui.Size, undefined));
    for (labels, sizes) |label, *size| size.* = .{ .width = @intCast(label.len + 2), .height = 1 };
    const areas = try s.once(@as([labels.len]Rect, undefined));
    const stack: zui.Stack = .{ .wrap = true, .gap = 1, .line_gap = 1 };
    for (stack.place(areas, s.area, sizes), labels) |area, label| {
        s.buf.fill(area, " ", Style.default.withBg(.blue));
        _ = s.buf.setString(area.x + 1, area.y, label, area.width -| 1, Style.default.withFg(.bright_white).withBg(.blue));
    }
}
```

## Reference

From [`src/widget/stack.zig`](../../src/widget/stack.zig).

```zig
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
    pub fn place(self: Stack, out: []Rect, area: Rect, sizes: []const Size) []Rect;
};
```
