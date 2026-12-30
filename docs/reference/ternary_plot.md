# TernaryPlot

`TernaryPlot`: three-component barycentric simplex triangle plot for
compositional ratios summing to `100%`.

![TernaryPlot](../screenshots/ternary_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTernaryPlot(s: *Stage) !void {
    try s.widget(zui.charts.TernaryPlot{
        .title = "Pastry Ratios",
        .apex_a = "Flour",
        .apex_b = "Water",
        .apex_c = "Butter",
        .selected = 0,
        .points = &.{
            .{ .label = "Croissant", .a = 48, .b = 24, .c = 28 },
            .{ .label = "Baguette", .a = 59, .b = 40, .c = 1 },
            .{ .label = "Brioche", .a = 44, .b = 20, .c = 36 },
            .{ .label = "Sable", .a = 52, .b = 8, .c = 40 },
            .{ .label = "Ramen", .a = 72, .b = 27, .c = 1 },
        },
    });
}
```

## Reference

From [`src/widget/ternary_plot.zig`](../../src/widget/ternary_plot.zig).

```zig
pub const TernaryPlot = struct {
    title: []const u8 = "Ternary",
    apex_a: []const u8 = "A",
    apex_b: []const u8 = "B",
    apex_c: []const u8 = "C",
    points: []const TernaryPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No compositions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    point_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    grid_muted_style: Style = Style.default.withDim(),
    axis_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn normalized(pt: TernaryPoint) [3]f64;

    pub fn handleKey(self: *TernaryPlot, key: Key) bool;

    pub fn handleMouse(self: *TernaryPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TernaryPlot, area: Rect, buf: *Buffer) void;
};

pub const TernaryPoint = struct {
    label: []const u8 = "",
    a: f64,
    b: f64,
    c: f64,
};
```
