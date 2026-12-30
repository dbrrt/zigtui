# RidgelinePlot

`RidgelinePlot`: the shapes of many distributions, one behind the other.

![RidgelinePlot](../screenshots/ridgeline_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRidgelinePlot(s: *Stage) !void {
    const names = [_][]const u8{ "noon", "afternoon", "evening", "late" };
    const colors = [_]zui.Color{ .cyan, .green, .yellow, .red };
    const ridges = try s.once(@as([names.len]zui.charts.Ridge, @splat(.{})));
    for (ridges, names, colors, 0..) |*ridge, name, color, k| {
        const values = try s.arena.alloc(f64, 40);
        const middle = 9 + 6 * @as(f64, @floatFromInt(k));
        for (values, 0..) |*v, i| {
            const x: f64 = @floatFromInt(i);
            v.* = @exp(-(x - middle) * (x - middle) / 26) + 0.4 * @exp(-(x - middle - 9) * (x - middle - 9) / 12);
        }
        ridge.* = .{ .label = name, .values = values, .color = color };
    }
    try s.widget(zui.charts.RidgelinePlot{ .ridges = ridges, .ticks = &.{ "0 min", "wait", "60 min" } });
}
```

## Reference

From [`src/widget/ridgeline_plot.zig`](../../src/widget/ridgeline_plot.zig).

```zig
pub const RidgelinePlot = struct {
    /// The first one is at the back.
    ridges: []const Ridge = &.{},
    /// Rows that a ridge can reach up, over the ones behind it.
    height: u16 = 3,
    /// Titles spread evenly from the left to the right end.
    ticks: []const []const u8 = &.{},
    style: Style = .{},
    label_style: Style = Style.default.withDim(),

    pub fn render(self: RidgelinePlot, area: Rect, buf: *Buffer) void;
};

pub const Ridge = struct {
    label: []const u8 = "",
    /// How much there is from the lowest to the highest value, evenly spread.
    values: []const f64 = &.{},
    color: Color = .blue,
};
```
