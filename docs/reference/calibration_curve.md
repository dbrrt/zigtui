# CalibrationCurve

`CalibrationCurve`: predicted probability bins vs observed empirical
frequency plotted against the ideal `y = x` diagonal with Brier readout.

![CalibrationCurve](../screenshots/calibration_curve.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCalibrationCurve(s: *Stage) !void {
    try s.widget(zui.charts.CalibrationCurve{
        .title = "No-Show Calibration",
        .selected = 3,
        .bins = &.{
            .{ .predicted = 0.08, .observed = 0.07, .count = 90 },
            .{ .predicted = 0.24, .observed = 0.22, .count = 75 },
            .{ .predicted = 0.42, .observed = 0.46, .count = 60 },
            .{ .predicted = 0.62, .observed = 0.54, .count = 48 },
            .{ .predicted = 0.80, .observed = 0.78, .count = 34 },
            .{ .predicted = 0.94, .observed = 0.91, .count = 20 },
        },
    });
}
```

## Reference

From [`src/widget/calibration_curve.zig`](../../src/widget/calibration_curve.zig).

```zig
pub const CalibrationCurve = struct {
    title: []const u8 = "Calibration",
    bins: []const CalibrationBin = &.{},
    /// Optional explicit Brier score; if `null`, weighted bin MSE is displayed.
    brier_score: ?f64 = null,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No bins",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    over_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    under_info_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn computedBrier(self: CalibrationCurve) f64;

    pub fn handleKey(self: *CalibrationCurve, key: Key) bool;

    pub fn handleMouse(self: *CalibrationCurve, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CalibrationCurve, area: Rect, buf: *Buffer) void;
};

pub const CalibrationBin = struct {
    predicted: f64,
    observed: f64,
    count: u32 = 1,
};
```
