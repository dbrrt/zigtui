# ViewStackOf

`ViewStackOf`: screens on top of each other, with the way back shown
above.

```zig
const Screen = union(enum) { orders, order: u32 };
views: zui.ViewStackOf(Screen) = .init(.orders, "Orders"),

self.views.push(.{ .order = 42 }, "Order 42", self.focus.index);
if (self.views.handleKey(key)) |focus| self.focus.set(focus);
```

![ViewStackOf](../screenshots/view_stack_of.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawViewStackOf(s: *Stage) !void {
    const Screen = enum { orders, order, dish };
    const views = try s.keep(@as(zui.ViewStackOf(Screen), .init(.orders, "Orders")));
    if (s.first) {
        views.push(.order, "Order 42", 0);
        views.push(.dish, "Ramen", 0);
    }
    try s.show(views, s.area);
    _ = try s.on(views.bodyArea(s.area), zui.Paragraph{ .content = "\nNo egg, extra noodles\nTable 7, in 12 minutes" });
}
```

## Reference

From [`src/widget/view_stack.zig`](../../src/widget/view_stack.zig).

```zig
pub fn ViewStackOf(comptime View: type) type {
    return struct {
        views: [max_views]View = undefined,
        titles: [max_views][]const u8 = undefined,
        /// What had the focus on each when the next one opened.
        focus: [max_views]usize = @splat(0),
        len: usize = 0,
        crumbs: Breadcrumbs = .{ .items = &.{}, .ellipsis = "…" },

        /// One more replaces the topmost.
        pub const max_views = 16;

        pub fn init(view: View, title: []const u8) Self;

        pub fn current(self: *const Self) View;

        /// Opens a view. `focus` is the number of what has the focus now, to
        /// get it back. `title` must stay valid.
        pub fn push(self: *Self, view: View, title: []const u8, focus: usize) void;

        /// Goes back by one, and returns what had the focus there. Null at
        /// the first view.
        pub fn pop(self: *Self) ?usize;

        /// Goes back to the view at `index`, the first being 0.
        pub fn popTo(self: *Self, index: usize) ?usize;

        /// Escape and Alt+Left go back. Returns what to focus then, and null
        /// for other keys and at the first view.
        pub fn handleKey(self: *Self, key: Key) ?usize;

        /// A left press on a title goes back to it, as `handleKey` does.
        pub fn handleMouse(self: *Self, event: MouseEvent, area: Rect) ?usize;

        /// What is left for the view itself.
        pub fn bodyArea(_: *const Self, area: Rect) Rect;

        /// Draws the titles, in the first row.
        pub fn render(self: Self, area: Rect, buf: *Buffer) void;
    };
}
```
