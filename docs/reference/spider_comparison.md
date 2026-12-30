# SpiderComparison

`SpiderComparison`: multi-entity overlaid radar polygons paired with a
per-entity delta table for the currently selected spoke.

![SpiderComparison](../screenshots/spider_comparison.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSpiderComparison(s: *Stage) !void {
    try s.widget(zui.charts.SpiderComparison{
        .title = "Tasting Scorecard",
        .selected_axis = 0,
        .axes = &.{ "Umami", "Aroma", "Texture", "Balance", "Finish" },
        .entities = &.{
            .{ .name = "Shoyu", .values = &.{ 9.2, 8.8, 8.4, 9.0, 8.6 } },
            .{ .name = "Miso", .values = &.{ 9.6, 8.1, 9.0, 8.3, 9.1 } },
            .{ .name = "Shio", .values = &.{ 7.9, 9.3, 8.2, 9.4, 8.0 } },
        },
    });
}
```

## Reference

From [`src/widget/spider_comparison.zig`](../../src/widget/spider_comparison.zig).

```zig
pub const SpiderComparison = struct {
    title: []const u8 = "Spider Compare",
    axes: []const []const u8 = &.{},
    entities: []const SpiderEntity = &.{},
    /// `0` auto-scales to the maximum observed spoke value.
    max_value: f64 = 0,
    selected_axis: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No axes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *SpiderComparison, key: Key) bool;

    pub fn handleMouse(self: *SpiderComparison, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SpiderComparison, area: Rect, buf: *Buffer) void;
};

pub const SpiderEntity = struct {
    name: []const u8,
    values: []const f64,
};
```
