# Spectrogram

`Spectrogram`: scrolling time-by-frequency acoustic/RF intensity waterfall
shaded across a thermal color ramp with a 2D frequency-time cursor.

![Spectrogram](../screenshots/spectrogram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSpectrogram(s: *Stage) !void {
    try s.widget(zui.charts.Spectrogram{
        .title = "Wok Sear Acoustic FFT",
        .max_freq_hz = 8000,
        .selected_frame = 4,
        .selected_bin = 3,
        .frames = &.{
            &.{ -58, -46, -34, -28, -36, -48 },
            &.{ -54, -40, -26, -18, -28, -44 },
            &.{ -50, -34, -18, -11, -20, -38 },
            &.{ -48, -30, -14, -7, -15, -32 },
            &.{ -46, -28, -12, -5, -13, -30 },
            &.{ -49, -33, -17, -10, -19, -36 },
            &.{ -53, -39, -24, -16, -26, -42 },
            &.{ -56, -44, -31, -23, -33, -46 },
        },
    });
}
```

## Reference

From [`src/widget/spectrogram.zig`](../../src/widget/spectrogram.zig).

```zig
pub const Spectrogram = struct {
    title: []const u8 = "Spectrogram",
    /// Time slices (`frames[t][bin]`, bin `0` = lowest frequency).
    frames: []const []const f64 = &.{},
    max_freq_hz: f64 = 4000,
    selected_frame: usize = 0,
    selected_bin: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No spectrum",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    floor_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *Spectrogram, key: Key) bool;

    pub fn handleMouse(self: *Spectrogram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Spectrogram, area: Rect, buf: *Buffer) void;
};
```
