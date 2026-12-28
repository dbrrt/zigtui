# Breadcrumbs

`Breadcrumbs`: the path to the current view, as a row of badges.

![Breadcrumbs](../screenshots/breadcrumbs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBreadcrumbs(s: *Stage) !void {
    try s.widget(zui.Breadcrumbs{
        .items = &.{ "menu", "orders", "42" },
        .style = Style.default.withFg(.black).withBg(.cyan),
        .active_style = Style.default.withFg(.black).withBg(.yellow),
    });
}
```

## Reference

From [`src/widget/breadcrumbs.zig`](../../src/widget/breadcrumbs.zig).

```zig
pub const Breadcrumbs = struct {
    /// Outermost first. The last one is the current view.
    items: []const []const u8,
    style: Style = Style.default.withDim(),
    active_style: Style = Style.default.withReverse(),
    open: []const u8 = " <",
    close: []const u8 = "> ",
    /// Blank columns between badges.
    gap: u16 = 1,
    /// Stands in for the crumbs left out. The outermost one then stays.
    ellipsis: []const u8 = "",

    /// Outer crumbs are dropped first, so the current view stays visible.
    pub fn render(self: Breadcrumbs, area: Rect, buf: *Buffer) void;

    /// The index of the crumb under a left press, to go back to it. `area`
    /// is the one passed to `render`.
    pub fn handleMouse(self: Breadcrumbs, event: MouseEvent, area: Rect) ?usize;
};
```
