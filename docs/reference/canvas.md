# Canvas

`Canvas` and `Chart`: sub-cell plotting with braille characters.

Each terminal cell holds a 2×4 grid of braille dots, so a canvas has
eight times the resolution of the cells it covers. Dots accumulate
directly into the buffer — the existing braille glyph in a cell is
decoded, the new dot is OR'd in, and the result written back — so
plotting needs no scratch allocation.

![Canvas](../screenshots/canvas.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCanvas(s: *Stage) !void {
    var canvas = zui.Canvas.init(s.buf, s.area);
    // A dot is about square, so equal units keep circles round.
    canvas.x_bounds = .{ 0, 56 };
    canvas.y_bounds = .{ 0, 32 };
    canvas.style = Style.default.withFg(.cyan);
    canvas.circle(14, 16, 12);
    canvas.fillCircle(14, 16, 5);
    canvas.style = Style.default.withFg(.yellow);
    canvas.rect(32, 6, 52, 26);
    canvas.line(32, 6, 52, 26);
    canvas.text(34, 29, "canvas", .{});
}
```

## Reference

From [`src/widget/canvas.zig`](../../src/widget/canvas.zig).

```zig
/// A drawing surface over a rectangle of the buffer.
///
/// Unlike the other widgets this is not a `render(area, buf)` type: you
/// construct it around a buffer and call drawing methods, because the
/// shapes come from your own data.
pub const Canvas = struct {
    buf: *Buffer,
    area: Rect,
    /// Logical coordinate range mapped across the area's width.
    x_bounds: [2]f64 = .{ 0, 1 },
    /// Logical range mapped across the height, increasing upwards.
    y_bounds: [2]f64 = .{ 0, 1 },
    style: Style = .{},

    pub fn init(buf: *Buffer, area: Rect) Canvas;

    pub fn dotWidth(self: Canvas) u32;

    pub fn dotHeight(self: Canvas) u32;

    /// Plots a single point in logical coordinates.
    pub fn point(self: *Canvas, x: f64, y: f64) void;

    /// Draws a straight line between two logical points.
    pub fn line(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void;

    /// Outlines the rectangle with these opposite corners.
    pub fn rect(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void;

    pub fn circle(self: *Canvas, x: f64, y: f64, radius: f64) void;

    pub fn fillRect(self: *Canvas, x0: f64, y0: f64, x1: f64, y1: f64) void;

    pub fn fillCircle(self: *Canvas, x: f64, y: f64, radius: f64) void;

    /// Lights every dot for which `shape.contains(x, y)` is true.
    pub fn fill(self: *Canvas, shape: anytype) void;

    /// Writes text starting at a logical point. It replaces the dots there.
    pub fn text(self: *Canvas, x: f64, y: f64, string: []const u8, style: Style) void;
};

/// One series of a `Chart`.
pub const Dataset = struct {
    name: []const u8 = "",
    /// Values an equal distance apart, at x = 0, 1, 2 and so on.
    values: []const f64 = &.{},
    /// Pairs of x and y, used instead of `values`.
    points: []const [2]f64 = &.{},
    style: Style = .{},
    mode: Mode = .line,

    pub const Mode = enum { line, points };
};

pub const Axis = struct {
    title: []const u8 = "",
    /// Defaults to the range of the data.
    bounds: ?[2]f64 = null,
    /// About this many labels, at round values.
    ticks: u16 = 5,
    /// Labels spread evenly along the axis, used instead of numbers.
    labels: []const []const u8 = &.{},
};

/// Colors for the parts of a chart that have none of their own.
pub const series_colors = [_]style_mod.Color{ .blue, .green, .yellow, .magenta, .cyan, .red };

/// The style of a part, with a color by its index if it has none.
pub fn seriesStyle(style: Style, index: usize) Style;

/// Where `value` is between two bounds, from 0 to 1.
pub fn position(value: f64, bounds: [2]f64) f64;

/// The range from the smallest to the largest value, made wide enough to
/// project onto. Without any value `lo` is above `hi`.
pub fn usableRange(lo: f64, hi: f64) [2]f64;

/// Names at the top right of a plot. The items have a `name`, a `style` and
/// maybe a `symbol`.
pub fn drawLegend(items: anytype, plot: Rect, style: Style, buf: *Buffer) void;
```
