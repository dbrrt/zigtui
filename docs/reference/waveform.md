# Waveform

`Waveform`: audio amplitude envelope rendered with sub-cell eighth-blocks,
a scrubbable playhead line, and named region markers.

![Waveform](../screenshots/waveform.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWaveform(s: *Stage) !void {
    try s.widget(zui.Waveform{
        .title = "pass_bell.wav",
        .playhead = 0.38,
        .duration_ms = 2_400,
        .playing = true,
        .samples = &.{
            0.08, 0.25, 0.92, 1.00, 0.84, 0.72, 0.61, 0.53,
            0.46, 0.40, 0.35, 0.30, 0.78, 0.88, 0.68, 0.52,
            0.39, 0.29, 0.21, 0.15, 0.11, 0.08, 0.05, 0.03,
        },
        .markers = &.{
            .{ .position = 0.10, .label = "Strike" },
            .{ .position = 0.52, .label = "Chime" },
        },
    });
}
```

## Reference

From [`src/widget/waveform.zig`](../../src/widget/waveform.zig).

```zig
pub const Waveform = struct {
    title: []const u8 = "",
    samples: []const f64 = &.{},
    markers: []const WaveformMarker = &.{},
    playhead: f64 = 0,
    duration_ms: u64 = 0,
    playing: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No audio",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    played_accent_style: Style = Style.default.withFg(.cyan),
    playhead_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    marker_success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    pub fn handleKey(self: *Waveform, key: Key) bool;

    pub fn handleMouse(self: *Waveform, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Waveform, area: Rect, buf: *Buffer) void;
};

pub const WaveformMarker = struct {
    /// Normalized position in `0.0..1.0`.
    position: f64,
    label: []const u8,
};
```
