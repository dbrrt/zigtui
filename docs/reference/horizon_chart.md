# HorizonChart

`HorizonChart`: many series in one row each. A value that does not fit in
the row starts again from the bottom in a stronger color.

![HorizonChart](../screenshots/horizon_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHorizonChart(s: *Stage) !void {
    const names = [_][]const u8{ "ramen", "rice", "tea", "soup", "wine", "bread" };
    const series = try s.once(@as([names.len]zui.charts.HorizonSeries, @splat(.{})));
    for (series, names, 0..) |*one, name, k| {
        const values = try s.arena.alloc(f64, 46);
        for (values, 0..) |*v, i| {
            const t: f64 = @floatFromInt(i + k * 9);
            v.* = 20 + 18 * @sin(t / 6) + 7 * @cos(t * 1.3 + @as(f64, @floatFromInt(k)));
        }
        one.* = .{ .name = name, .values = values };
    }
    try s.widget(zui.charts.HorizonChart{ .series = series, .max = 45 });
}
```

## Reference

From [`src/widget/horizon_chart.zig`](../../src/widget/horizon_chart.zig).

```zig
pub const HorizonChart = struct {
    series: []const HorizonSeries = &.{},
    /// The value of a cell that is full in the strongest color, or null for
    /// the highest one of each series.
    max: ?f64 = null,
    /// From the weakest to the strongest.
    band_styles: []const Style = &.{ Style.default.withFg(.blue), Style.default.withFg(.cyan), Style.default.withFg(.yellow), Style.default.withFg(.red) },
    show_values: bool = true,
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    label_style: Style = .{},

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *HorizonChart, key: Key, area: Rect) bool;

    /// The wheel scrolls.
    pub fn handleMouse(self: *HorizonChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HorizonChart, area: Rect, buf: *Buffer) void;
};

pub const HorizonSeries = struct {
    name: []const u8 = "",
    /// The oldest first.
    values: []const f64 = &.{},
};
```
