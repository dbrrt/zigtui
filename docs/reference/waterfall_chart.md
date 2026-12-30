# WaterfallChart

`WaterfallChart`: what adds to a sum and what takes from it, each step
starting where the last one ended.

![WaterfallChart](../screenshots/waterfall_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWaterfallChart(s: *Stage) !void {
    try s.widget(zui.charts.WaterfallChart{
        .steps = &.{
            .{ .label = "food", .change = 38_000 },
            .{ .label = "drinks", .change = 17_500 },
            .{ .label = "earned", .is_total = true },
            .{ .label = "staff", .change = -21_000 },
            .{ .label = "groceries", .change = -14_200 },
            .{ .label = "rent", .change = -8_000 },
            .{ .label = "catering", .change = 4_600 },
            .{ .label = "left", .is_total = true },
        },
    });
}
```

## Reference

From [`src/widget/waterfall_chart.zig`](../../src/widget/waterfall_chart.zig).

```zig
pub const WaterfallChart = struct {
    steps: []const WaterfallStep = &.{},
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    down_style: Style = Style.default.withFg(.red),
    total_style: Style = Style.default.withFg(.blue),
    line_style: Style = Style.default.withDim(),

    /// The sum after a step.
    pub fn sumAt(self: WaterfallChart, i: usize) f64;

    pub fn render(self: WaterfallChart, area: Rect, buf: *Buffer) void;
};

pub const WaterfallStep = struct {
    label: []const u8 = "",
    /// Added to the sum. For a total, it is left out.
    change: f64 = 0,
    /// Draws the sum so far from zero.
    is_total: bool = false,
};
```
