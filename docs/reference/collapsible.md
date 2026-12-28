# Collapsible

`Collapsible`: a heading that shows or hides what is under it.

Render the body into `bodyArea`, which is empty while closed.

![Collapsible](../screenshots/collapsible.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCollapsible(s: *Stage) !void {
    const open = try s.keep(@as(zui.Collapsible, .{ .title = .{ .text = "Allergens" }, .expanded = true, .focused = true }));
    try s.show(open, s.area);
    _ = try s.on(open.bodyArea(s.area), zui.Paragraph{ .content = "egg\nwheat" });
    _ = try s.on(s.at(0, 3, 24, 1), zui.Collapsible{ .title = .{ .text = "Nutrition" } });
}
```

## Reference

From [`src/widget/collapsible.zig`](../../src/widget/collapsible.zig).

```zig
pub const Collapsible = struct {
    title: Content = .{ .text = "" },
    expanded: bool = false,
    focused: bool = false,
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    /// Columns the body is moved to the right.
    indent: u16 = 2,

    pub fn toggle(self: *Collapsible) void;

    /// Rows it takes with a body of this height.
    pub fn height(self: Collapsible, body_height: u16) u16;

    pub fn bodyArea(self: Collapsible, area: Rect) Rect;

    /// Enter and Space toggle, Right opens and Left closes. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Collapsible, key: Key) bool;

    /// A left press on the heading toggles. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Collapsible, event: MouseEvent, area: Rect) bool;

    /// Draws the heading only.
    pub fn render(self: Collapsible, area: Rect, buf: *Buffer) void;
};
```
