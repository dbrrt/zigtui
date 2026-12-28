# Sparkline

`Sparkline`: a compact bar series drawn with block characters.

![Sparkline](../screenshots/sparkline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSparkline(s: *Stage) !void {
    const covers = [_]u64{ 2, 5, 9, 14, 22, 30, 27, 19, 12, 25, 34, 41, 38, 26, 15, 8 };
    try s.widget(zui.Sparkline{
        .data = &covers,
        .style = Style.default.withFg(.green),
        .thresholds = &.{.{ .from = 30, .style = Style.default.withFg(.yellow) }},
    });
}
```

## Reference

From [`src/widget/sparkline.zig`](../../src/widget/sparkline.zig).

```zig
pub const Sparkline = struct {
    data: []const u64 = &.{},
    /// Used instead of `data` when not empty. Values below zero hang down
    /// from a line between the two.
    values: []const f64 = &.{},
    /// Value mapped to a full-height bar. Defaults to the largest datum.
    max: ?u64 = null,
    style: Style = .{},
    /// Styles for bars from a value on, in rising order.
    thresholds: []const Threshold = &.{},
    /// Which end the most recent sample sits at. When the series is
    /// longer than the area, the oldest samples are dropped either way.
    direction: enum { left_to_right, right_to_left } = .left_to_right,

    pub const Threshold = struct { from: f64, style: Style };

    pub fn render(self: Sparkline, area: Rect, buf: *Buffer) void;
};

/// Nine fill levels, from empty to a full block.
pub const levels = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

/// The last `capacity` samples of a series, in order and in one slice:
///
/// ```zig
/// self.load.push(value);
/// (zui.Sparkline{ .values = self.load.slice() }).render(area, buf);
/// ```
pub fn Samples(comptime T: type, comptime capacity: usize) type {
    return struct {
        /// Every sample is stored twice, `capacity` apart, so the last ones
        /// are always next to each other somewhere.
        items: [capacity * 2]T = undefined,
        at: usize = 0,
        len: usize = 0,

        pub fn push(self: *Self, sample: T) void;

        pub fn slice(self: *const Self) []const T;

        pub fn last(self: *const Self) ?T;
    };
}
```
