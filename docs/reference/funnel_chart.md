# FunnelChart

`FunnelChart`: how many get from one step to the next, and where most of
them are lost.

![FunnelChart](../screenshots/funnel_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFunnelChart(s: *Stage) !void {
    try s.widget(zui.charts.FunnelChart{
        .steps = &.{
            .{ .label = "walked by", .value = 4200 },
            .{ .label = "read the menu", .value = 2600 },
            .{ .label = "came in", .value = 740 },
            .{ .label = "ordered", .value = 690 },
            .{ .label = "had dessert", .value = 310 },
        },
    });
}
```

## Reference

From [`src/widget/funnel_chart.zig`](../../src/widget/funnel_chart.zig).

```zig
pub const FunnelChart = struct {
    steps: []const FunnelStep = &.{},
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.blue),
    /// The step that loses the largest part.
    worst_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),

    /// The part of the step before that is left, or null for the first one.
    pub fn kept(self: FunnelChart, i: usize) ?f64;

    /// The step that loses the largest part of the one before it.
    pub fn worst(self: FunnelChart) ?usize;

    pub fn render(self: FunnelChart, area: Rect, buf: *Buffer) void;
};

pub const FunnelStep = struct {
    label: []const u8 = "",
    value: f64 = 0,
};
```
