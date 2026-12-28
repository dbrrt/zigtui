# Rating

`Rating`: a score in stars.

![Rating](../screenshots/rating.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRating(s: *Stage) !void {
    try s.widget(zui.Rating{ .value = 4, .label = " 4 of 5" });
}
```

## Reference

From [`src/widget/rating.zig`](../../src/widget/rating.zig).

```zig
pub const Rating = struct {
    value: u8 = 0,
    max: u8 = 5,
    focused: bool = false,
    /// Only show it.
    read_only: bool = false,
    symbol: []const u8 = "★",
    empty_symbol: []const u8 = "☆",
    /// Shown after the stars.
    label: []const u8 = "",
    filled_style: Style = Style.default.withFg(.yellow),
    unfilled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withBold(),
    label_style: Style = .{},

    /// Left and Right change it by one, a digit sets it, and Home and End go
    /// to the ends. Returns whether the key was consumed.
    pub fn handleKey(self: *Rating, key: Key) bool;

    /// A left press sets it, and one on the last star that is lit clears it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *Rating, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Rating, area: Rect, buf: *Buffer) void;
};
```
