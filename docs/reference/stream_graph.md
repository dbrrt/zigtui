# StreamGraph

`StreamGraph`: center-baseline stacked organic ThemeRiver flow layers
showing category volume shifts over time at half-block resolution.

![StreamGraph](../screenshots/stream_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStreamGraph(s: *Stage) !void {
    try s.widget(zui.charts.StreamGraph{
        .title = "Service Course Flow",
        .selected_layer = 0,
        .selected_step = 4,
        .layers = &.{
            .{ .name = "Ramen", .values = &.{ 10, 26, 44, 52, 48, 30, 14 } },
            .{ .name = "Gyoza", .values = &.{ 6, 18, 28, 34, 32, 22, 10 } },
            .{ .name = "Skewers", .values = &.{ 4, 10, 20, 28, 36, 32, 18 } },
            .{ .name = "Sake", .values = &.{ 2, 6, 14, 24, 38, 42, 28 } },
        },
    });
}
```

## Reference

From [`src/widget/stream_graph.zig`](../../src/widget/stream_graph.zig).

```zig
pub const StreamGraph = struct {
    title: []const u8 = "StreamGraph",
    layers: []const StreamLayer = &.{},
    selected_layer: usize = 0,
    selected_step: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No layers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    pub fn handleKey(self: *StreamGraph, key: Key) bool;

    pub fn handleMouse(self: *StreamGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StreamGraph, area: Rect, buf: *Buffer) void;
};

pub const StreamLayer = struct {
    name: []const u8,
    values: []const f64,
};
```
