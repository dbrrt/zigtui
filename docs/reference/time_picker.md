# TimePicker

`TimePicker`: hours, minutes and seconds.

![TimePicker](../screenshots/time_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTimePicker(s: *Stage) !void {
    try s.widget(zui.TimePicker{ .hour = 19, .minute = 30, .part = .minute, .twelve_hour = true, .show_seconds = true, .focused = true });
}
```

## Reference

From [`src/widget/time_picker.zig`](../../src/widget/time_picker.zig).

```zig
pub const TimePicker = struct {
    /// 0 to 23, also when shown with 12 hours.
    hour: u8 = 0,
    minute: u8 = 0,
    second: u8 = 0,
    part: Part = .hour,
    show_seconds: bool = false,
    twelve_hour: bool = false,
    /// Up and Down change the minutes by this many.
    minute_step: u8 = 1,
    focused: bool = false,
    /// Whether the next digit is the second one of a number.
    typing: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),

    pub const Part = enum { hour, minute, second, half };

    pub fn secondsOfDay(self: TimePicker) u32;

    /// Digits type, Up and Down change the part under the cursor, and Left
    /// and Right go to the next one. A and P choose the half of the day.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *TimePicker, key: Key) bool;

    pub fn width(self: *const TimePicker) u16;

    /// A left press goes to a part, and the wheel changes the one under it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *TimePicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TimePicker, area: Rect, buf: *Buffer) void;
};
```
