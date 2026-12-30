# ParallelCoords

`ParallelCoords`: multi-attribute records plotted across normalized vertical
axes with Braille polylines, axis focus, and record selection.

![ParallelCoords](../screenshots/parallel_coords.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawParallelCoords(s: *Stage) !void {
    try s.widget(zui.charts.ParallelCoords{
        .title = "Ramen Profiles",
        .selected = 1,
        .active_axis = 2,
        .axes = &.{
            .{ .label = "Salt", .min = 0, .max = 10 },
            .{ .label = "Rich", .min = 0, .max = 10 },
            .{ .label = "Umami", .min = 0, .max = 10 },
            .{ .label = "Spice", .min = 0, .max = 10 },
        },
        .records = &.{
            .{ .name = "Shoyu", .values = &.{ 7.5, 4.0, 8.5, 1.5 } },
            .{ .name = "Tonkotsu", .values = &.{ 6.5, 9.5, 9.0, 2.5 } },
            .{ .name = "Tantan", .values = &.{ 7.0, 8.0, 7.5, 8.5 } },
        },
    });
}
```

## Reference

From [`src/widget/parallel_coords.zig`](../../src/widget/parallel_coords.zig).

```zig
pub const ParallelCoords = struct {
    title: []const u8 = "Parallel",
    axes: []const ParallelAxis = &.{},
    records: []const ParallelRecord = &.{},
    selected: usize = 0,
    active_axis: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No parallel axes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    line_info_style: Style = Style.default.withFg(.blue),
    highlight_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    axis_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),

    pub fn handleKey(self: *ParallelCoords, key: Key) bool;

    pub fn handleMouse(self: *ParallelCoords, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ParallelCoords, area: Rect, buf: *Buffer) void;
};

pub const ParallelAxis = struct {
    label: []const u8,
    min: f64 = 0,
    max: f64 = 1,
};

pub const ParallelRecord = struct {
    name: []const u8,
    values: []const f64,
};
```
