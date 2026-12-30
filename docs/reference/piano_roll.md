# PianoRoll

`PianoRoll`: pitch-by-step MIDI note grid with velocity shading, bar
dividers, note labels, and playhead cursor.

![PianoRoll](../screenshots/piano_roll.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPianoRoll(s: *Stage) !void {
    try s.widget(zui.PianoRoll{
        .title = "Service Chime",
        .steps = 32,
        .steps_per_bar = 8,
        .base_pitch = 60,
        .playhead = 8,
        .notes = &.{
            .{ .pitch = 65, .start = 16, .length = 10, .velocity = 112 },
            .{ .pitch = 64, .start = 8, .length = 8, .velocity = 104 },
            .{ .pitch = 62, .start = 4, .length = 4, .velocity = 78 },
            .{ .pitch = 60, .start = 0, .length = 8, .velocity = 110 },
            .{ .pitch = 60, .start = 24, .length = 6, .velocity = 72 },
        },
    });
}
```

## Reference

From [`src/widget/piano_roll.zig`](../../src/widget/piano_roll.zig).

```zig
pub const PianoRoll = struct {
    title: []const u8 = "Piano Roll",
    notes: []const PianoNote = &.{},
    steps: u16 = 16,
    steps_per_bar: u16 = 4,
    /// Lowest visible MIDI pitch (bottom row of the roll).
    base_pitch: u8 = 60,
    playhead: u16 = 0,
    show_header: bool = true,
    show_keys: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    loud_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    soft_info_style: Style = Style.default.withFg(.cyan),
    playhead_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Left/Right steps the playhead; Up/Down shifts the visible pitch window.
    pub fn handleKey(self: *PianoRoll, key: Key) bool;

    pub fn handleMouse(self: *PianoRoll, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PianoRoll, area: Rect, buf: *Buffer) void;
};

pub const PianoNote = struct {
    /// MIDI note number (`60` is `C4`).
    pitch: u8,
    /// Starting step index.
    start: u16,
    /// Duration in steps.
    length: u16 = 1,
    /// Velocity (`0..127`) controlling block shading.
    velocity: u8 = 100,
};
```
