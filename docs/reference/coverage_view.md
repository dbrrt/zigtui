# CoverageView

`CoverageView`: code with how often each line ran, and what never ran
marked.

![CoverageView](../screenshots/coverage_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCoverageView(s: *Stage) !void {
    try s.widget(zui.dev.CoverageView{
        .language = zui.syntax.Language.named("zig"),
        .selected = 3,
        .hits = &.{ 1841, 1841, 22, 0, null, 1819, 1819, null },
        .content =
        \\fn serve(order: Order) !void {
        \\    if (!order.isSet()) {
        \\        if (order.takeaway) return;
        \\        return error.TableNotSet;
        \\    }
        \\    try carry(order.soup);
        \\    order.done = true;
        \\}
        ,
    });
}
```

## Reference

From [`src/widget/coverage_view.zig`](../../src/widget/coverage_view.zig).

```zig
pub const CoverageView = struct {
    content: []const u8 = "",
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    /// For each line how often it ran. Null is a line without code.
    hits: []const ?u64 = &.{},
    selected: usize = 0,
    offset: usize = 0,
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    covered_style: Style = Style.default.withFg(.green),
    missed_style: Style = Style.default.withFg(.red),
    gutter_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Count = struct { covered: usize = 0, lines: usize = 0 };

    pub fn count(self: CoverageView) Count;

    /// The arrow and paging keys move, and `n` and `N` go to the next and the
    /// previous part that never ran.
    pub fn handleKey(self: *CoverageView, key: Key, area: Rect) bool;

    /// A click selects a line and the wheel scrolls.
    pub fn handleMouse(self: *CoverageView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CoverageView, area: Rect, buf: *Buffer) void;
};
```
