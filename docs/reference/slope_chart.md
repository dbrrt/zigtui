# SlopeChart

`SlopeChart`: what changed between two moments, a line for each thing from
its old value to its new one.

![SlopeChart](../screenshots/slope_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSlopeChart(s: *Stage) !void {
    try s.widget(zui.charts.SlopeChart{
        .before = "spring",
        .after = "autumn",
        .highlighted = 1,
        .items = &.{
            .{ .label = "ramen", .before = 82, .after = 96 },
            .{ .label = "soup", .before = 24, .after = 71 },
            .{ .label = "ice tea", .before = 64, .after = 18 },
            .{ .label = "rice", .before = 45, .after = 45 },
        },
    });
}
```

## Reference

From [`src/widget/slope_chart.zig`](../../src/widget/slope_chart.zig).

```zig
pub const SlopeChart = struct {
    items: []const SlopeItem = &.{},
    /// Titles of the two sides.
    before: []const u8 = "",
    after: []const u8 = "",
    /// This one is drawn bold.
    highlighted: ?usize = null,
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    down_style: Style = Style.default.withFg(.red),
    same_style: Style = Style.default.withFg(.blue),
    title_style: Style = Style.default.withDim(),

    pub fn render(self: SlopeChart, area: Rect, buf: *Buffer) void;
};

pub const SlopeItem = struct {
    label: []const u8 = "",
    before: f64 = 0,
    after: f64 = 0,
};
```
