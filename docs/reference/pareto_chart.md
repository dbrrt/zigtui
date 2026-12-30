# ParetoChart

`ParetoChart`: causes in the order they come in, with each bar's share and
the running total so the vital few stand apart from the rest.

![ParetoChart](../screenshots/pareto_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawParetoChart(s: *Stage) !void {
    try s.widget(zui.charts.ParetoChart{
        .items = &.{
            .{ .label = "cold broth", .value = 44 },
            .{ .label = "slow bill", .value = 28 },
            .{ .label = "missing spoon", .value = 12 },
            .{ .label = "wrong tea", .value = 7 },
            .{ .label = "noisy table", .value = 4 },
        },
    });
}
```

## Reference

From [`src/widget/pareto_chart.zig`](../../src/widget/pareto_chart.zig).

```zig
pub const ParetoChart = struct {
    items: []const ParetoItem = &.{},
    /// Running share up to which causes count among the vital few.
    cutoff: f64 = 0.8,
    style: Style = .{},
    /// Bars up to and including the item that crosses `cutoff`.
    vital_style: Style = Style.default.withFg(.yellow),
    bar_style: Style = Style.default.withFg(.blue),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Sum of positive finite values.
    pub fn total(self: ParetoChart) f64;

    /// Running share from `0` to `1` at `index`.
    pub fn cumulative(self: ParetoChart, index: usize) f64;

    pub fn render(self: ParetoChart, area: Rect, buf: *Buffer) void;
};

pub const ParetoItem = struct {
    label: []const u8 = "",
    value: f64 = 0,
};
```
