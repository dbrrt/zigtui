# ArcDiagram

`ArcDiagram`: linear node axis with semicircular above/below Braille arcs
weighted by link strength and direction.

![ArcDiagram](../screenshots/arc_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawArcDiagram(s: *Stage) !void {
    try s.widget(zui.charts.ArcDiagram{
        .title = "Kitchen Handoffs",
        .selected = 4,
        .nodes = &.{ "Prep", "Broth", "Noodle", "Grill", "Pass" },
        .links = &.{
            .{ .source = 0, .target = 1, .weight = 14 },
            .{ .source = 0, .target = 2, .weight = 11 },
            .{ .source = 1, .target = 4, .weight = 19 },
            .{ .source = 2, .target = 4, .weight = 17 },
            .{ .source = 0, .target = 3, .weight = 13 },
            .{ .source = 3, .target = 4, .weight = 15 },
        },
    });
}
```

## Reference

From [`src/widget/arc_diagram.zig`](../../src/widget/arc_diagram.zig).

```zig
pub const ArcDiagram = struct {
    title: []const u8 = "Arc Diagram",
    nodes: []const []const u8 = &.{},
    links: []const ArcLink = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    above_accent_style: Style = Style.default.withFg(.cyan),
    below_info_style: Style = Style.default.withFg(.magenta),
    heavy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    node_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ArcDiagram, key: Key) bool;

    pub fn handleMouse(self: *ArcDiagram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ArcDiagram, area: Rect, buf: *Buffer) void;
};

pub const ArcLink = struct {
    source: usize,
    target: usize,
    weight: f64 = 1.0,
    /// When `true`, draws the semicircular arc below the linear node axis.
    below: bool = false,
};
```
