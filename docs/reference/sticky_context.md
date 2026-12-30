# StickyContext

`StickyContext`: the heads of the blocks that the first line on screen is
in, such as its function and its loop. It goes on top of a `CodeView`.

![StickyContext](../screenshots/sticky_context.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStickyContext(s: *Stage) !void {
    const code =
        \\fn serveAll(tables: []Table) !void {
        \\    var waiting: usize = 0;
        \\    for (tables) |*table| {
        \\        if (table.order) |order| {
        \\            waiting += 1;
        \\            for (order.dishes) |dish| {
        \\                try carry(dish, table);
        \\            }
        \\            table.order = null;
        \\            waiting -= 1;
        \\        }
        \\    }
        \\    try report(waiting);
        \\}
    ;
    const zig = zui.syntax.Language.named("zig");
    const view = try s.keep(zui.CodeView{ .content = code, .language = zig, .scroll = 8 });
    const context = try s.keep(zui.code.StickyContext{ .content = code, .language = zig });
    context.line = view.scroll;
    const rows = @min(context.height(), s.area.height);
    try s.show(context, s.at(0, 0, s.area.width, rows));
    try s.show(view, s.at(0, rows, s.area.width, s.area.height - rows));
}
```

## Reference

From [`src/widget/sticky_context.zig`](../../src/widget/sticky_context.zig).

```zig
pub const StickyContext = struct {
    content: []const u8 = "",
    /// The first line on screen, counted from zero: the `scroll` of the view
    /// below.
    line: usize = 0,
    /// The innermost ones are shown when there are more.
    max_rows: u16 = 3,
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    line_numbers: bool = true,
    first_line: usize = 1,
    tab_width: u16 = 4,
    opened: ?usize = null,
    style: Style = .{},
    gutter_style: Style = Style.default.withDim(),
    /// Under the last row, to tell it from the code.
    edge_style: Style = Style.default.withUnderline(),

    /// The line that was clicked on, counted from zero, once.
    pub fn takeOpened(self: *StickyContext) ?usize;

    /// Rows it needs. Give it that many at the top of the view.
    pub fn height(self: StickyContext) u16;

    /// A click on a row opens the line that it shows.
    pub fn handleMouse(self: *StickyContext, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StickyContext, area: Rect, buf: *Buffer) void;
};
```
