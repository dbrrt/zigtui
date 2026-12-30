# PowerSpectrum

`PowerSpectrum`: periodogram / power spectral density (`dB/Hz`) curve with
automatic harmonic peak detection markers (`▲`).

![PowerSpectrum](../screenshots/power_spectrum.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPowerSpectrum(s: *Stage) !void {
    try s.widget(zui.charts.PowerSpectrum{
        .title = "Hood Blower PSD",
        .peak_prominence_db = 12.0,
        .selected = 3,
        .bins = &.{
            .{ .freq_hz = 10, .power_db = -72 },
            .{ .freq_hz = 30, .power_db = -66 },
            .{ .freq_hz = 50, .power_db = -58 },
            .{ .freq_hz = 60, .power_db = -22 },
            .{ .freq_hz = 85, .power_db = -64 },
            .{ .freq_hz = 120, .power_db = -34 },
            .{ .freq_hz = 150, .power_db = -68 },
            .{ .freq_hz = 180, .power_db = -44 },
            .{ .freq_hz = 215, .power_db = -71 },
            .{ .freq_hz = 240, .power_db = -53 },
            .{ .freq_hz = 280, .power_db = -74 },
        },
    });
}
```

## Reference

From [`src/widget/power_spectrum.zig`](../../src/widget/power_spectrum.zig).

```zig
pub const PowerSpectrum = struct {
    title: []const u8 = "Power Spectrum",
    bins: []const PsdBin = &.{},
    /// Local maxima above `noise_floor + peak_prominence_db` receive `▲` markers.
    peak_prominence_db: f64 = 12.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No spectrum",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    peak_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isPeak(self: PowerSpectrum, idx: usize, floor_db: f64) bool;

    pub fn handleKey(self: *PowerSpectrum, key: Key) bool;

    pub fn handleMouse(self: *PowerSpectrum, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PowerSpectrum, area: Rect, buf: *Buffer) void;
};

pub const PsdBin = struct {
    freq_hz: f64,
    power_db: f64,
};
```
