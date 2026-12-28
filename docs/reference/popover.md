# Popover

`Popover`: a box next to something, such as a button, for any content.

```zig
const area = popover.place(frame.area);
popover.render(area, frame.buffer);     // after the rest of the frame
self.list.render(popover.bodyArea(area), frame.buffer);
```

![Popover](../screenshots/popover.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPopover(s: *Stage) !void {
    const button = s.at(1, 0, 11, 1);
    _ = try s.on(button, zui.Button{ .label = "Sort by" });
    const popover = try s.keep(@as(zui.Popover, .{ .anchor = button, .size = .{ .width = 14, .height = 3 } }));
    const place = popover.place(s.area);
    try s.show(popover, place);
    _ = try s.on(popover.bodyArea(place), zui.List{ .items = &.{ "Name", "Price", "Rating" }, .selected = 1 });
}
```

## Reference

From [`src/widget/popover.zig`](../../src/widget/popover.zig).

```zig
pub const Popover = struct {
    /// What it belongs to.
    anchor: Rect,
    /// Of the content, without the border.
    size: geometry.Size,
    side: Side = .below,
    /// Which edges line up.
    alignment: rich.Alignment = .left,
    title: []const u8 = "",
    borders: block_mod.BorderSet = .rounded,
    style: Style = .{},

    /// Where it goes on `screen`.
    pub fn place(self: Popover, screen: Rect) Rect;

    pub fn bodyArea(self: Popover, area: Rect) Rect;

    /// Draws the empty box. `area` comes from `place`.
    pub fn render(self: Popover, area: Rect, buf: *Buffer) void;
};

pub const Side = enum { above, below, left, right };

/// The area for something of `size` next to `anchor`: on `side`, or on the
/// opposite one if there is more room. It is moved and cut to stay on
/// `screen`.
pub fn placeBeside(wanted_anchor: Rect, screen: Rect, size: geometry.Size, side: Side, alignment: rich.Alignment) Rect;
```
