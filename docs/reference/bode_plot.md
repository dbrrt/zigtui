# BodePlot

`BodePlot`: dual stacked log-frequency Bode plots of magnitude (`dB`) and
phase (`deg`) with `0 dB` / `-180 deg` stability reference lines.

![BodePlot](../screenshots/bode_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBodePlot(s: *Stage) !void {
    try s.widget(zui.charts.BodePlot{
        .title = "Sous-Vide PID Loop",
        .selected = 3,
        .points = &.{
            .{ .freq_hz = 0.05, .mag_db = 24.0, .phase_deg = -12 },
            .{ .freq_hz = 0.2, .mag_db = 18.5, .phase_deg = -38 },
            .{ .freq_hz = 0.8, .mag_db = 9.0, .phase_deg = -76 },
            .{ .freq_hz = 2.5, .mag_db = 0.4, .phase_deg = -122 },
            .{ .freq_hz = 8.0, .mag_db = -11.0, .phase_deg = -164 },
            .{ .freq_hz = 25.0, .mag_db = -23.5, .phase_deg = -196 },
        },
    });
}
```

## Reference

From [`src/widget/bode_plot.zig`](../../src/widget/bode_plot.zig).

```zig
pub const BodePlot = struct {
    title: []const u8 = "Bode Plot",
    points: []const BodePoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No response",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    mag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    phase_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *BodePlot, key: Key) bool;

    pub fn handleMouse(self: *BodePlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BodePlot, area: Rect, buf: *Buffer) void;
};

pub const BodePoint = struct {
    freq_hz: f64,
    mag_db: f64,
    phase_deg: f64,
};
```
