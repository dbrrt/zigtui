# SmithChart

`SmithChart`: normalized RF impedance reflection grid (`Gamma = (z-1)/(z+1)`)
plotting load trajectories against constant-resistance and VSWR circles.

![SmithChart](../screenshots/smith_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSmithChart(s: *Stage) !void {
    try s.widget(zui.charts.SmithChart{
        .title = "Induction Wok Coil",
        .vswr_circle = 2.0,
        .selected = 2,
        .points = &.{
            .{ .r = 0.42, .x = -0.85, .freq_mhz = 24.0 },
            .{ .r = 0.72, .x = -0.36, .freq_mhz = 25.5 },
            .{ .r = 1.04, .x = 0.06, .freq_mhz = 27.1 },
            .{ .r = 1.38, .x = 0.48, .freq_mhz = 28.5 },
            .{ .r = 1.82, .x = 0.92, .freq_mhz = 30.0 },
        },
    });
}
```

## Reference

From [`src/widget/smith_chart.zig`](../../src/widget/smith_chart.zig).

```zig
pub const SmithChart = struct {
    title: []const u8 = "Smith Chart",
    points: []const ImpedancePoint = &.{},
    /// Target VSWR circle (`<= 1` disables the VSWR ring).
    vswr_circle: f64 = 2.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No impedance",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    trace_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    vswr_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn gammaOf(pt: ImpedancePoint) [2]f64;

    pub fn vswrOf(pt: ImpedancePoint) f64;

    pub fn handleKey(self: *SmithChart, key: Key) bool;

    pub fn handleMouse(self: *SmithChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SmithChart, area: Rect, buf: *Buffer) void;
};

pub const ImpedancePoint = struct {
    /// Normalized resistance `R / Z0` (`>= 0`).
    r: f64,
    /// Normalized reactance `X / Z0`.
    x: f64,
    freq_mhz: f64 = 0,
};
```
