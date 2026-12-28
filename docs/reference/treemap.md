# Treemap

`Treemap`: rectangles that divide up an area by value.

![Treemap](../screenshots/treemap.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTreemap(s: *Stage) !void {
    try s.widget(zui.Treemap{ .items = &.{
        .{ .label = "Ramen", .value = 420 }, .{ .label = "Tacos", .value = 260 }, .{ .label = "Pasta", .value = 180 },
        .{ .label = "Tea", .value = 90 },    .{ .label = "Pho", .value = 70 },    .{ .label = "Wine", .value = 60 },
    } });
}
```

## Reference

From [`src/widget/treemap.zig`](../../src/widget/treemap.zig).

```zig
pub const Treemap = struct {
    /// Best sorted, the largest first.
    items: []const TreemapItem,
    selected: usize = 0,
    focused: bool = false,
    label_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),

    /// Where an item is drawn. Empty when it is too small to show.
    pub fn itemArea(self: Treemap, index: usize, area: Rect) Rect;

    /// Left and Right go through the items, Home and End to the ends.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Treemap, key: Key) bool;

    /// A left press selects. Returns whether the event was consumed.
    pub fn handleMouse(self: *Treemap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Treemap, area: Rect, buf: *Buffer) void;
};

pub const TreemapItem = struct {
    label: []const u8 = "",
    /// Items at 0 or below are not drawn.
    value: f64,
    /// Shown under the label. Defaults to the value.
    detail: ?[]const u8 = null,
    /// Without a background it gets a color by its index.
    style: Style = .{},
};
```
