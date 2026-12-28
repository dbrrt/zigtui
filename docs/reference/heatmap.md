# Heatmap

`Heatmap`: a matrix with a color for each value, or the days of a year.

![Heatmap](../screenshots/heatmap.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHeatmap(s: *Stage) !void {
    try s.widget(zui.Heatmap{
        .values = &.{ &.{ 2, 5, 14, 9, 4, 12 }, &.{ 1, 6, 12, 7, 5, 16 }, &.{ 3, 9, 19, 12, 8, 24 } },
        .row_labels = &.{ "Thu", "Fri", "Sat" },
        .column_labels = &.{ "10h", "11h", "12h", "13h", "18h", "19h" },
        .column_width = 5,
        .gap = 1,
        .show_values = true,
        .show_scale = true,
    });
}
```

## Reference

From [`src/widget/heatmap.zig`](../../src/widget/heatmap.zig).

```zig
pub const Heatmap = struct {
    /// Rows of values. Null, or a missing one, is left blank.
    values: []const []const ?f64 = &.{},
    /// One value per day, used instead of `values`. Each column is a week.
    days: []const ?f64 = &.{},
    /// Row of the first day, 0 to 6.
    first_weekday: u3 = 0,
    row_labels: []const []const u8 = &.{},
    /// One per column. A label may run on over blank ones after it, as the
    /// month names of a year do.
    column_labels: []const []const u8 = &.{},
    /// Defaults to the smallest and the largest value.
    bounds: ?[2]f64 = null,
    /// From the lowest value to the highest.
    colors: []const Color.Rgb = &default_colors,
    column_width: u16 = 2,
    gap: u16 = 0,
    /// Write the values into the cells.
    show_values: bool = false,
    /// Add a row that explains the colors.
    show_scale: bool = false,
    /// First column shown.
    offset: usize = 0,
    label_style: Style = Style.default.withDim(),

    pub const default_colors = [_]Color.Rgb{
        .{ .r = 22, .g = 37, .b = 58 },   .{ .r = 30, .g = 80, .b = 125 },
        .{ .r = 40, .g = 145, .b = 160 }, .{ .r = 120, .g = 205, .b = 130 },
        .{ .r = 250, .g = 230, .b = 80 },
    };

    pub fn rowCount(self: Heatmap) usize;

    pub fn columnCount(self: Heatmap) usize;

    pub fn valueAt(self: Heatmap, row: usize, column: usize) ?f64;

    /// The color at a place from 0 to 1.
    pub fn colorAt(self: Heatmap, at: f64) Color.Rgb;

    pub fn render(self: Heatmap, area: Rect, buf: *Buffer) void;
};
```
