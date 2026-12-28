# ContextMenu

`ContextMenu`: a menu at the pointer or next to something, with menus
inside it.

```zig
.mouse => |m| if (m.button == .right) self.menu.openAt(.init(m.col, m.row, 1, 1)),
if (self.menu.takeChosen()) |id| switch (@as(Action, @enumFromInt(id))) { ... }
self.menu.render(frame.area, frame.buffer);   // after the rest of the frame
```

![ContextMenu](../screenshots/context_menu.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContextMenu(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "ramen      12\ntacos       9\npho        11\ndal         8" });
    const menu = try s.keep(@as(zui.ContextMenu, .{ .items = &.{ .{ .label = "Edit", .key = "e" }, .{ .label = "Duplicate", .key = "d" }, .separator, .{ .label = "Delete", .key = "del" } } }));
    if (s.first) {
        menu.openAt(.init(6, 1, 1, 1));
        menu.path[0] = 1;
    }
    try s.show(menu, s.area);
}
```

## Reference

From [`src/widget/context_menu.zig`](../../src/widget/context_menu.zig).

```zig
pub const ContextMenu = struct {
    items: []const MenuItem = &.{},
    anchor: Rect = .{},
    is_open: bool = false,
    /// The selected item of each menu that is open.
    path: [max_depth]?usize = @splat(null),
    /// How many menus are open inside the first one.
    depth: usize = 0,
    chosen: ?usize = null,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),

    /// Menus inside each other. Deeper ones do not open.
    pub const max_depth = 6;

    /// Opens below `anchor`, or above it where there is more room.
    pub fn openAt(self: *ContextMenu, anchor: Rect) void;

    pub fn close(self: *ContextMenu) void;

    /// The `id` of the item that was chosen, once.
    pub fn takeChosen(self: *ContextMenu) ?usize;

    /// Up and Down move, Right and Left go into and out of a menu, Enter
    /// chooses, Escape goes back, and a letter goes to the next item that
    /// starts with it. Returns whether the key was consumed, which is false
    /// for Left and Right when there is nowhere to go.
    pub fn handleKey(self: *ContextMenu, key: Key) bool;

    /// The pointer selects and opens what is inside, a left press chooses,
    /// and one elsewhere closes the menu. `screen` is the area given to
    /// `render`. Returns whether the event was consumed.
    pub fn handleMouse(self: *ContextMenu, event: MouseEvent, screen: Rect) bool;

    pub fn render(self: ContextMenu, screen: Rect, buf: *Buffer) void;
};

pub const MenuItem = struct {
    label: []const u8,
    /// What `takeChosen` returns, such as the number of an enum value.
    id: usize = 0,
    /// The key that does the same, shown at the right. `MenuBar` also reacts
    /// to it.
    key: []const u8 = "",
    disabled: bool = false,
    /// Shows whether something is on.
    checked: ?bool = null,
    /// Opens another menu instead of being chosen.
    items: []const MenuItem = &.{},
    is_separator: bool = false,

    pub const separator: MenuItem = .{ .label = "", .is_separator = true };
};
```
