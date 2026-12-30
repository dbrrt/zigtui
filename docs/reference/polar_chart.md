# PolarChart

`PolarChart`: angle-by-radius series plotted over concentric Braille rings
and cardinal degree spokes.

![PolarChart](../screenshots/polar_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPolarChart(s: *Stage) !void {
    try s.widget(zui.charts.PolarChart{
        .title = "Wood Oven Ring (C)",
        .selected_point = 2,
        .series = &.{
            .{
                .name = "Hearth",
                .points = &.{
                    .{ .angle_deg = 0, .radius = 390 },
                    .{ .angle_deg = 45, .radius = 420 },
                    .{ .angle_deg = 90, .radius = 445 },
                    .{ .angle_deg = 135, .radius = 430 },
                    .{ .angle_deg = 180, .radius = 375 },
                    .{ .angle_deg = 225, .radius = 350 },
                    .{ .angle_deg = 270, .radius = 340 },
                    .{ .angle_deg = 315, .radius = 365 },
                },
            },
            .{
                .name = "Dome",
                .points = &.{
                    .{ .angle_deg = 0, .radius = 310 },
                    .{ .angle_deg = 90, .radius = 335 },
                    .{ .angle_deg = 180, .radius = 295 },
                    .{ .angle_deg = 270, .radius = 285 },
                },
            },
        },
    });
}
```

## Reference

From [`src/widget/polar_chart.zig`](../../src/widget/polar_chart.zig).

```zig
pub const PolarChart = struct {
    title: []const u8 = "Polar",
    series: []const PolarSeries = &.{},
    selected_series: usize = 0,
    selected_point: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No polar data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *PolarChart, key: Key) bool;

    pub fn handleMouse(self: *PolarChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PolarChart, area: Rect, buf: *Buffer) void;
};

pub const PolarPoint = struct {
    angle_deg: f64,
    radius: f64,
};

pub const PolarSeries = struct {
    name: []const u8,
    points: []const PolarPoint,
    closed: bool = true,
};
```
