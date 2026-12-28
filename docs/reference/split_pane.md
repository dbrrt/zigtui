# SplitPane

`SplitPane`: two panes with a divider that can be moved.

Render your widgets into `panes(area).first` and `.second`. The position
is a share of the space, so it survives a resize.

![SplitPane](../screenshots/split_pane.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSplitPane(s: *Stage) !void {
    const split = try s.keep(@as(zui.SplitPane, .{ .ratio = 0.35, .focused = true }));
    const panes = split.panes(s.area);
    try s.show(split, s.area);
    _ = try s.on(panes.first, zui.List{ .items = &.{ "Mains", "Drinks", "Sweets" }, .selected = 0 });
    _ = try s.on(panes.second, zui.Paragraph{ .content = "Ramen\nPasta\nTacos\nPho" });
}
```

## Reference

From [`src/widget/split_pane.zig`](../../src/widget/split_pane.zig).

```zig
pub const SplitPane = struct {
    /// `horizontal` puts the panes side by side.
    direction: geometry.Direction = .horizontal,
    /// Share of the first pane, from 0 to 1.
    ratio: f32 = 0.5,
    /// Cells a pane keeps, as long as there is room for both.
    min_first: u16 = 1,
    min_second: u16 = 1,
    /// Whether `handleKey` reacts. The divider then stands out.
    focused: bool = false,
    style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withBold(),
    dragging: bool = false,

    pub const Panes = struct { first: Rect, divider: Rect, second: Rect };

    pub fn panes(self: SplitPane, area: Rect) Panes;

    /// Arrows along the direction move the divider, and Home and End take it
    /// to its limits. Returns whether the key was consumed. `area` is the
    /// one passed to `render`.
    pub fn handleKey(self: *SplitPane, key: Key, area: Rect) bool;

    /// Dragging the divider moves it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *SplitPane, event: MouseEvent, area: Rect) bool;

    /// Draws the divider only.
    pub fn render(self: SplitPane, area: Rect, buf: *Buffer) void;
};
```
