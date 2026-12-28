# KeyRecorder

`KeyRecorder`: a control that takes the next key pressed, for a screen
where keys can be chosen.

`keymap.chordName` and `keymap.parseChord` turn the key into text and
back, for a configuration file.

![KeyRecorder](../screenshots/key_recorder.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyRecorder(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 34, 1), zui.KeyRecorder{ .recording = true, .focused = true });
    _ = try s.on(s.at(0, 1, 34, 1), zui.KeyRecorder{ .value = zui.keymap.parseChord("ctrl+s"), .taken = &.{.{ .key = "ctrl+s", .name = "Save" }} });
}
```

## Reference

From [`src/widget/key_recorder.zig`](../../src/widget/key_recorder.zig).

```zig
pub const KeyRecorder = struct {
    value: ?Key = null,
    /// Waiting for a key.
    recording: bool = false,
    focused: bool = false,
    /// Keys that already do something.
    taken: []const Taken = &.{},
    placeholder: []const u8 = "none",
    prompt: []const u8 = "press a key…",
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    placeholder_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),

    pub const Taken = struct {
        /// Such as `ctrl+s`, see `keymap.parseChord`.
        key: []const u8,
        /// What it does.
        name: []const u8,
    };

    /// Enter or Space starts recording, and Backspace clears. While
    /// recording every key counts, except Escape, which cancels. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *KeyRecorder, key: Key) bool;

    /// A left press starts recording. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *KeyRecorder, event: MouseEvent, area: Rect) bool;

    /// What the chosen key already does, or null when it is free.
    pub fn conflict(self: KeyRecorder) ?[]const u8;

    pub fn render(self: KeyRecorder, area: Rect, buf: *Buffer) void;
};
```
