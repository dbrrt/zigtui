# Slider

`Slider`: pick a value from a range along a track.

![Slider](../screenshots/slider.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSlider(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 28, 1), zui.Slider{ .value = 10, .min = 0, .max = 30, .suffix = "%", .focused = true });
    _ = try s.on(s.at(0, 1, 28, 2), zui.Slider{ .value = 12, .high = 20, .max = 24, .suffix = "h", .ticks = &.{
        .{ .value = 0, .label = "0" }, .{ .value = 12, .label = "noon" }, .{ .value = 24, .label = "24" },
    } });
}
```

## Reference

From [`src/widget/slider.zig`](../../src/widget/slider.zig).

```zig
pub const Slider = struct {
    value: i64 = 0,
    min: i64 = 0,
    max: i64 = 100,
    step: i64 = 1,
    focused: bool = false,
    style: Style = .{},
    filled_style: Style = .{},
    unfilled_style: Style = Style.default.withDim(),
    thumb_style: Style = .{},
    focused_thumb_style: Style = Style.default.withReverse(),
    filled_symbol: []const u8 = "━",
    unfilled_symbol: []const u8 = "─",
    thumb_symbol: []const u8 = "●",
    direction: enum { horizontal, vertical } = .horizontal,
    /// The upper end of a range. When set there are two thumbs, and `value`
    /// is the lower one.
    high: ?i64 = null,
    /// The thumb that keys move.
    active: enum { low, high } = .low,
    /// Labels along the track, in order.
    ticks: []const Tick = &.{},
    tick_style: Style = Style.default.withDim(),
    dragging: bool = false,
    /// Append the value after the track.
    show_value: bool = true,
    /// Rendered after the value, e.g. "%".
    suffix: []const u8 = "",

    pub const Tick = struct { value: i64, label: []const u8 = "" };

    /// Moves the active thumb. The two never pass each other.
    pub fn set(self: *Slider, value: i64) void;

    /// Position along the track, in [0, 1].
    pub fn ratio(self: Slider) f32;

    /// Left/Right step, Home/End jump to the bounds, PageUp/PageDown
    /// move in larger increments. With two thumbs, Space goes to the other.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Slider, key: Key) bool;

    /// A left press moves the nearest thumb there and a drag takes it along.
    /// The wheel steps. Returns whether the event was consumed. `area` is
    /// the one passed to `render`.
    pub fn handleMouse(self: *Slider, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Slider, area: Rect, buf: *Buffer) void;
};
```
