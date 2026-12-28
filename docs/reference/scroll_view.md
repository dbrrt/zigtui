# ScrollView

`ScrollView`: a window onto content larger than its area.

Draw the content into a `Buffer` of your own, as large as it needs to be,
and point `content` at it:

```zig
self.page.reset();                                  // a Buffer on the model
self.drawEverything(self.page.area, &self.page);
self.scroll.content = &self.page;
self.scroll.render(area, frame.buffer);
```

![ScrollView](../screenshots/scroll_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawScrollView(s: *Stage) !void {
    const page = try s.once(if (s.first) try zui.Buffer.init(s.arena, .init(0, 0, 48, 14)) else undefined);
    (zui.BarChart{ .bars = &.{
        .{ .label = "Ramen", .value = 42 }, .{ .label = "Pasta", .value = 31 }, .{ .label = "Tacos", .value = 17 },
        .{ .label = "Pho", .value = 24 },   .{ .label = "Sushi", .value = 38 }, .{ .label = "Curry", .value = 12 },
    }, .bar_style = Style.default.withFg(.yellow) }).render(page.area, page);
    try s.widget(zui.ScrollView{ .content = page, .y = 2 });
}
```

## Reference

From [`src/widget/scroll_view.zig`](../../src/widget/scroll_view.zig).

```zig
pub const ScrollView = struct {
    content: ?*const Buffer = null,
    /// Column and row of the content at the top left.
    x: usize = 0,
    y: usize = 0,
    focused: bool = true,
    /// Show a bar at the right and the bottom when there is more that way.
    scrollbars: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withDim(),
    dragging: enum { none, vertical, horizontal } = .none,

    /// The part of `area` that shows content, without the bars.
    pub fn viewArea(self: ScrollView, area: Rect) Rect;

    /// Scrolls to a place, or as near as the content allows.
    pub fn scrollTo(self: *ScrollView, x: usize, y: usize, area: Rect) void;

    /// Scrolls just far enough to show `target`, a part of the content.
    pub fn reveal(self: *ScrollView, target: Rect, area: Rect) void;

    /// Arrows, Page Up and Down, Home and End scroll. Returns whether the
    /// key was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *ScrollView, key: Key, area: Rect) bool;

    /// The wheel scrolls, sideways with Shift, and the bars can be dragged.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *ScrollView, event: MouseEvent, area: Rect) bool;

    /// The position in the content under a position on screen, to pass a
    /// click on to what is there.
    pub fn toContent(self: ScrollView, pos: geometry.Position, area: Rect) ?geometry.Position;

    pub fn render(self: ScrollView, area: Rect, buf: *Buffer) void;
};
```
