# SegmentedControl

`SegmentedControl`: one choice out of a few, side by side.

![SegmentedControl](../screenshots/segmented_control.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSegmentedControl(s: *Stage) !void {
    try s.widget(zui.SegmentedControl{ .options = &.{ "Small", "Medium", "Large" }, .selected = 1, .focused = true });
}
```

## Reference

From [`src/widget/segmented_control.zig`](../../src/widget/segmented_control.zig).

```zig
pub const SegmentedControl = struct {
    options: []const []const u8,
    selected: usize = 0,
    focused: bool = false,
    /// Give every option the same share of the area.
    stretch: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    focused_style: Style = Style.default.withReverse().withBold(),
    border_style: Style = Style.default.withDim(),

    pub fn width(self: SegmentedControl) u16;

    /// Left and Right change the choice, Home and End go to the ends.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *SegmentedControl, key: Key) bool;

    /// A left press chooses the option under it. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *SegmentedControl, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SegmentedControl, area: Rect, buf: *Buffer) void;
};
```
