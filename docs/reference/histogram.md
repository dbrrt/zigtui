# Histogram

`Histogram`: how many values fall into each part of a range.

![Histogram](../screenshots/histogram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHistogram(s: *Stage) !void {
    const bins = try s.keep([_]u64{ 1, 2, 4, 9, 14, 17, 15, 11, 8, 5, 3, 1, 1 });
    try s.widget(zui.Histogram{ .bins = bins, .bounds = .{ 0, 26 }, .x_axis = .{ .title = "min" }, .y_axis = .{} });
}
```

## Reference

From [`src/widget/histogram.zig`](../../src/widget/histogram.zig).

```zig
pub const Histogram = struct {
    /// Values counted in each bin, all of the same width.
    bins: []const u64,
    /// Range that the bins divide up, for the x axis.
    bounds: [2]f64 = .{ 0, 1 },
    x_axis: ?Axis = null,
    y_axis: ?Axis = null,
    axis_style: Style = Style.default.withDim(),
    filled_style: Style = Style.default.withFg(.blue),

    /// Counts values into `out`, one entry per bin. The bins go from the
    /// smallest value to the largest unless there are `bounds`. Values
    /// outside of those are left out.
    pub fn count(values: []const f64, bounds: ?[2]f64, out: []u64) Histogram;

    pub fn render(self: Histogram, area: Rect, buf: *Buffer) void;
};
```
