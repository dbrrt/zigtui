# Gauge

`Gauge`: a progress bar with an optional centered label.

![Gauge](../screenshots/gauge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGauge(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 24, 1), zui.Gauge{ .ratio = 0.68, .label = "68%" });
    _ = try s.on(s.at(0, 2, 24, 1), zui.Gauge{
        .ratio = 0.9,
        .segments = 8,
        .thresholds = &.{.{ .from = 0.8, .style = Style.default.withBg(.red) }},
    });
}
```

## Reference

From [`src/widget/gauge.zig`](../../src/widget/gauge.zig).

```zig
pub const Gauge = struct {
    /// Progress in [0, 1]; values outside are clamped.
    ratio: f32,
    style: Style = .{},
    filled_style: Style = Style.default.withReverse(),
    label: []const u8 = "",
    /// Character used for the filled portion. The default relies on the
    /// background color; set it to "█" for a solid bar instead.
    filled_symbol: []const u8 = " ",
    /// A vertical bar fills from the bottom.
    direction: enum { horizontal, vertical } = .horizontal,
    /// Divide the bar into this many blocks, 0 for none.
    segments: u16 = 0,
    /// End the bar within a cell.
    smooth: bool = false,
    /// Styles for the filled part from a ratio on, in rising order.
    thresholds: []const Threshold = &.{},
    /// When the progress is unknown: a block moves to and fro. Count this
    /// up on every tick.
    indeterminate: ?usize = null,

    pub fn render(self: Gauge, area: Rect, buf: *Buffer) void;

    /// Builds a gauge from a count out of a total, guarding divide-by-zero.
    pub fn fromCount(done: usize, total: usize) Gauge;
};

/// A style that applies from `from` on.
pub const Threshold = struct { from: f32, style: Style };

/// The style of the last threshold reached, or null before the first.
pub fn levelStyle(thresholds: []const Threshold, value: f32) ?Style;

pub fn clamp(ratio: f32) f32;

/// The cells covered at `step` by a block that moves to and fro, or stays in
/// the middle when it has to hold still.
pub fn bounce(step: usize, length: u16, still: bool) [2]u16;
```
