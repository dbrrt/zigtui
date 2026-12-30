# DurationInput

`DurationInput`: segmented days, hours, minutes, and seconds editor driven
by arrow steps, digits, or mouse clicks.

![DurationInput](../screenshots/duration_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDurationInput(s: *Stage) !void {
    try s.widget(zui.DurationInput{
        .total_seconds = 6 * 3_600 + 45 * 60 + 30,
        .active = .hours,
    });
}
```

## Reference

From [`src/widget/duration_input.zig`](../../src/widget/duration_input.zig).

```zig
pub const DurationInput = struct {
    total_seconds: u64 = 0,
    max_seconds: u64 = 365 * 86_400,
    active: DurationField = .minutes,
    show_days: bool = true,
    show_seconds: bool = true,
    changed: bool = false,
    focused: bool = true,
    style: Style = .{},
    accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether the duration changed since the last check, once.
    pub fn takeChanged(self: *DurationInput) bool;

    /// Left/Right switches segment, Up/Down adjusts, and `0`-`9` types digits.
    pub fn handleKey(self: *DurationInput, key: Key) bool;

    /// Clicking a segment focuses it; scroll wheel steps its value.
    pub fn handleMouse(self: *DurationInput, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DurationInput, area: Rect, buf: *Buffer) void;
};

pub const DurationField = enum {
    days,
    hours,
    minutes,
    seconds,

    pub fn unitSeconds(self: DurationField) u64;

    pub fn suffix(self: DurationField) u8;
};
```
