# Drawer

`Drawer`: a panel that opens from an edge of the screen, over the content
or beside it. Render its content into `bodyArea`.

![Drawer](../screenshots/drawer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDrawer(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho" });
    try s.widget(zui.Clear{ .dim = true });
    const drawer = try s.keep(@as(zui.Drawer, .{ .is_open = true, .edge = .right, .size = .{ .length = 14 }, .title = " Cart" }));
    const panel = drawer.place(s.area);
    try s.show(drawer, panel);
    _ = try s.on(drawer.bodyArea(panel), zui.Paragraph{ .content = " 2 Ramen\n 1 Tea" });
}
```

## Reference

From [`src/widget/drawer.zig`](../../src/widget/drawer.zig).

```zig
pub const Drawer = struct {
    is_open: bool = false,
    edge: enum { left, right, top, bottom } = .left,
    /// How far it reaches into the screen.
    size: geometry.Constraint = .{ .percentage = 30 },
    title: []const u8 = "",
    borders: block_mod.BorderSet = .plain,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),

    /// The panel's area on `screen`. Empty while closed.
    pub fn place(self: Drawer, screen: Rect) Rect;

    /// What the panel leaves free. Lay the content out in it to have the
    /// drawer beside it, or in all of `screen` to have it on top.
    pub fn rest(self: Drawer, screen: Rect) Rect;

    pub fn bodyArea(self: Drawer, area: Rect) Rect;

    /// Escape closes it. Returns whether the key was consumed.
    pub fn handleKey(self: *Drawer, key: Key) bool;

    /// Draws the empty panel. `area` comes from `place`. Call it after the
    /// content.
    pub fn render(self: Drawer, area: Rect, buf: *Buffer) void;
};
```
