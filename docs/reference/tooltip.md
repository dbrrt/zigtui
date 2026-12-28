# Tooltip

`Tooltip`: a line or two of help next to a control.

```zig
if (self.show_help) (zui.Tooltip{
    .anchor = self.focus.areas.get(self.focus.current),
    .content = .{ .text = "Leave empty for no egg" },
}).render(frame.area, frame.buffer);
```

![Tooltip](../screenshots/tooltip.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTooltip(s: *Stage) !void {
    s.text(2, 2, "Extras: egg, nori");
    try s.widget(zui.Tooltip{ .anchor = s.at(10, 2, 9, 1), .content = .{ .text = "Up to four" } });
}
```

## Reference

From [`src/widget/tooltip.zig`](../../src/widget/tooltip.zig).

```zig
pub const Tooltip = struct {
    anchor: Rect,
    content: Content,
    side: popover.Side = .above,
    alignment: rich.Alignment = .left,
    max_width: u16 = 32,
    style: Style = Style.default.withReverse(),

    pub fn place(self: Tooltip, screen: Rect) Rect;

    /// Draws it next to the anchor. `area` is what it must stay in, usually
    /// the screen. Call it after the rest of the frame.
    pub fn render(self: Tooltip, area: Rect, buf: *Buffer) void;
};
```
