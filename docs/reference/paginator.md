# Paginator

`Paginator`: goes through a long list page by page.

![Paginator](../screenshots/paginator.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPaginator(s: *Stage) !void {
    try s.widget(zui.Paginator{ .total = 195, .page_size = 10, .page = 8, .focused = true });
}
```

## Reference

From [`src/widget/paginator.zig`](../../src/widget/paginator.zig).

```zig
pub const Paginator = struct {
    /// Items in all.
    total: usize,
    page_size: usize = 20,
    /// The current page, counted from 0.
    page: usize = 0,
    /// A page number being typed. Enter goes there.
    typed: usize = 0,
    focused: bool = false,
    /// Write which items these are, after the pages.
    show_range: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    value_style: Style = Style.default.withDim(),

    pub fn pageCount(self: Paginator) usize;

    /// The items on the current page, from and up to.
    pub fn range(self: Paginator) [2]usize;

    /// Changes the size of a page, and stays at the same items.
    pub fn setPageSize(self: *Paginator, size: usize) void;

    /// Left and Right go one page, Home and End to the ends. A number and
    /// Enter goes to that page. Returns whether the key was consumed.
    pub fn handleKey(self: *Paginator, key: Key) bool;

    /// A left press on a page goes there. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Paginator, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Paginator, area: Rect, buf: *Buffer) void;
};
```
