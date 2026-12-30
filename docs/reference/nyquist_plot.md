# NyquistPlot

`NyquistPlot`: complex-plane parametric open-loop transfer locus with unit
circle, conjugate mirror option, and `(-1, 0)` critical stability marker.

![NyquistPlot](../screenshots/nyquist_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNyquistPlot(s: *Stage) !void {
    try s.widget(zui.charts.NyquistPlot{
        .title = "Oven Thermal Locus",
        .selected = 3,
        .points = &.{
            .{ .re = 1.65, .im = -0.12, .freq_hz = 0.1 },
            .{ .re = 1.25, .im = -0.68, .freq_hz = 0.3 },
            .{ .re = 0.55, .im = -1.05, .freq_hz = 0.8 },
            .{ .re = -0.18, .im = -0.92, .freq_hz = 1.8 },
            .{ .re = -0.52, .im = -0.48, .freq_hz = 4.0 },
            .{ .re = -0.34, .im = -0.14, .freq_hz = 9.0 },
            .{ .re = 0.0, .im = 0.0, .freq_hz = 25.0 },
        },
    });
}
```

## Reference

From [`src/widget/nyquist_plot.zig`](../../src/widget/nyquist_plot.zig).

```zig
pub const NyquistPlot = struct {
    title: []const u8 = "Nyquist",
    points: []const NyquistPoint = &.{},
    show_mirror: bool = true,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No locus",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    locus_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    mirror_muted_style: Style = Style.default.withDim(),
    critical_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *NyquistPlot, key: Key) bool;

    pub fn handleMouse(self: *NyquistPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NyquistPlot, area: Rect, buf: *Buffer) void;
};

pub const NyquistPoint = struct {
    re: f64,
    im: f64,
    freq_hz: f64 = 0,
};
```
