# MenuBar

`MenuBar`: the menus of an app along the top of the screen.

Draw the bar with `render`, and call `renderPopup` after the rest of the
frame.

![MenuBar](../screenshots/menu_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMenuBar(s: *Stage) !void {
    const file = [_]zui.MenuItem{
        .{ .label = "New order", .key = "ctrl+n" },
        .{ .label = "Open recent", .items = &.{ .{ .label = "Table 4" }, .{ .label = "Table 7" } } },
        .separator,
        .{ .label = "Sound", .checked = true },
        .{ .label = "Print", .key = "ctrl+p", .disabled = true },
        .{ .label = "Quit", .key = "q" },
    };
    const bar = try s.once(@as(zui.MenuBar, .{ .menus = &.{ .{ .label = "File", .items = &file }, .{ .label = "Edit", .items = &.{} }, .{ .label = "View", .items = &.{} } } }));
    if (s.first) {
        bar.open(0, s.area);
        bar.popup.path[0] = 1;
        bar.popup.path[1] = 0;
        bar.popup.depth = 1;
    }
    try s.show(bar, s.area);
    bar.renderPopup(s.area, s.buf);
}
```

## Reference

From [`src/widget/menu_bar.zig`](../../src/widget/menu_bar.zig).

```zig
pub const MenuBar = struct {
    menus: []const Menu,
    selected: usize = 0,
    /// The menu that is open, and how menus look.
    popup: ContextMenu = .{},
    chosen: ?usize = null,
    style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withBold(),

    pub fn isOpen(self: *const MenuBar) bool;

    /// The `id` of the item that was chosen, once.
    pub fn takeChosen(self: *MenuBar) ?usize;

    /// Opens a menu. `area` is the one of the bar.
    pub fn open(self: *MenuBar, index: usize, area: Rect) void;

    /// F10 opens the first menu, and Alt with a letter the one that starts
    /// with it. Left and Right go to the next menu. While all are closed, the
    /// keys shown in the menus work. Returns whether the key was consumed.
    pub fn handleKey(self: *MenuBar, key: Key, area: Rect) bool;

    /// `area` is the one of the bar, and `screen` where menus may go.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *MenuBar, event: MouseEvent, area: Rect, screen: Rect) bool;

    pub fn render(self: MenuBar, area: Rect, buf: *Buffer) void;

    pub fn renderPopup(self: MenuBar, screen: Rect, buf: *Buffer) void;
};

pub const Menu = struct { label: []const u8, items: []const MenuItem };
```
