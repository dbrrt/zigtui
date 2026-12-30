# LollipopChart

`LollipopChart`: categories compared along one scale with thin stems ending
in a marker dot, plus an optional target line.

![LollipopChart](../screenshots/lollipop_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLollipopChart(s: *Stage) !void {
    try s.widget(zui.charts.LollipopChart{
        .target = 60,
        .items = &.{
            .{ .label = "miso ramen", .value = 94, .highlight = true },
            .{ .label = "pork gyoza", .value = 78 },
            .{ .label = "katsu curry", .value = 61 },
            .{ .label = "cold soba", .value = 47 },
            .{ .label = "yuzu mochi", .value = 33 },
        },
    });
}
```

## Reference

From [`src/widget/lollipop_chart.zig`](../../src/widget/lollipop_chart.zig).

```zig
pub const LollipopChart = struct {
    items: []const Lollipop = &.{},
    /// Optional reference value drawn as a vertical rule across all rows.
    target: ?f64 = null,
    style: Style = .{},
    dot_style: Style = Style.default.withFg(.cyan).withBold(),
    highlight_style: Style = Style.default.withFg(.yellow).withBold(),
    stem_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: LollipopChart, area: Rect, buf: *Buffer) void;
};

pub const Lollipop = struct {
    label: []const u8 = "",
    value: f64 = 0,
    highlight: bool = false,
};
```
