# AudioMixer

`AudioMixer`: multi-channel audio level meters with mute and solo flags,
peak-hold markers, and fader volume percentages.

![AudioMixer](../screenshots/audio_mixer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAudioMixer(s: *Stage) !void {
    try s.widget(zui.sys.AudioMixer{
        .selected = 0,
        .channels = &.{
            .{ .name = "dining", .level = 0.58, .peak = 0.82, .volume_pct = 75 },
            .{ .name = "bar", .level = 0.76, .peak = 0.92, .volume_pct = 85, .solo = true },
            .{ .name = "patio", .level = 0.40, .peak = 0.65, .volume_pct = 60, .muted = true },
            .{ .name = "kitchen", .level = 0.32, .peak = 0.55, .volume_pct = 50 },
        },
    });
}
```

## Reference

From [`src/widget/audio_mixer.zig`](../../src/widget/audio_mixer.zig).

```zig
pub const AudioMixer = struct {
    channels: []const MixerChannel = &.{},
    show_peaks: bool = true,
    show_volume: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No audio channels",
    focused: bool = true,
    style: Style = .{},
    ok_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow),
    clip_danger_style: Style = Style.default.withFg(.red).withBold(),
    peak_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: MixerAction, index: usize };

    /// Pending channel action (`mute`, `solo`, `volume_up`, `volume_down`), once.
    pub fn takeRequest(self: *AudioMixer) ?Request;

    /// `m` mutes, `s` solos, and Left/Right adjusts the selected channel's fader.
    pub fn handleKey(self: *AudioMixer, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *AudioMixer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AudioMixer, area: Rect, buf: *Buffer) void;
};

pub const MixerAction = enum { mute, solo, volume_up, volume_down };

pub const MixerChannel = struct {
    name: []const u8,
    level: f64 = 0,
    peak: f64 = 0,
    volume_pct: u8 = 100,
    muted: bool = false,
    solo: bool = false,
};
```
