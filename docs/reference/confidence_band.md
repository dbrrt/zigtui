# ConfidenceBand

`ConfidenceBand`: forecast trend line enclosed by shaded `50%` and `95%`
prediction interval bands with an interactive time-step cursor.

![ConfidenceBand](../screenshots/confidence_band.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConfidenceBand(s: *Stage) !void {
    try s.widget(zui.charts.ConfidenceBand{
        .title = "Covers Forecast",
        .selected = 5,
        .points = &.{
            .{ .mean = 110, .lo50 = 104, .hi50 = 116, .lo95 = 98, .hi95 = 122 },
            .{ .mean = 118, .lo50 = 110, .hi50 = 126, .lo95 = 101, .hi95 = 135 },
            .{ .mean = 126, .lo50 = 115, .hi50 = 137, .lo95 = 104, .hi95 = 148 },
            .{ .mean = 135, .lo50 = 122, .hi50 = 148, .lo95 = 108, .hi95 = 162 },
            .{ .mean = 142, .lo50 = 126, .hi50 = 158, .lo95 = 110, .hi95 = 174 },
            .{ .mean = 154, .lo50 = 136, .hi50 = 172, .lo95 = 118, .hi95 = 190 },
            .{ .mean = 162, .lo50 = 140, .hi50 = 184, .lo95 = 120, .hi95 = 204 },
        },
    });
}
```

## Reference

From [`src/widget/confidence_band.zig`](../../src/widget/confidence_band.zig).

```zig
pub const ConfidenceBand = struct {
    title: []const u8 = "Forecast",
    points: []const ForecastBandPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No forecast",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    band95_info_style: Style = Style.default.withFg(.blue),
    band50_accent_style: Style = Style.default.withFg(.cyan),
    mean_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ConfidenceBand, key: Key) bool;

    pub fn handleMouse(self: *ConfidenceBand, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConfidenceBand, area: Rect, buf: *Buffer) void;
};

pub const ForecastBandPoint = struct {
    mean: f64,
    lo50: f64,
    hi50: f64,
    lo95: f64,
    hi95: f64,
};
```
