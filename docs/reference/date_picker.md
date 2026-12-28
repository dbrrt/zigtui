# DatePicker

`DatePicker`: a date that is typed, or picked from a calendar.

Like `Select`, it draws in two parts: `render` the field, and
`renderPopup` last, over the rest.

![DatePicker](../screenshots/date_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDatePicker(s: *Stage) !void {
    const picker = try s.keep(@as(zui.DatePicker, .{ .calendar = .{ .cursor = .init(2027, 3, 11) }, .focused = true }));
    if (s.first) {
        picker.setValue(.init(2027, 3, 11));
        _ = picker.handleKey(.{ .code = .down });
    }
    const field = s.at(0, 0, 24, 1);
    try s.show(picker, field);
    picker.renderPopup(picker.popupArea(field, s.area), s.buf);
}
```

## Reference

From [`src/widget/date_picker.zig`](../../src/widget/date_picker.zig).

```zig
pub const DatePicker = struct {
    /// Its limits, names and styles apply to the popup. The cursor is where
    /// it opens as long as there is no date.
    calendar: Calendar,
    input: MaskedInput = .{ .pattern = "####-##-##" },
    is_open: bool = false,
    focused: bool = false,
    borders: BorderSet = .rounded,
    popup_style: Style = .{},
    arrow_style: Style = Style.default.withDim(),
    /// A date that does not exist or is not allowed.
    error_style: Style = Style.default.withFg(.red),

    /// The date, or null while it is not a whole and allowed one.
    pub fn value(self: *const DatePicker) ?Date;

    pub fn setValue(self: *DatePicker, date: ?Date) void;

    /// Whether something is typed that is not a date.
    pub fn isInvalid(self: *const DatePicker) bool;

    /// Digits type the date, and Down opens the calendar. There, Enter takes
    /// a day and Escape closes. Returns whether the key was consumed.
    pub fn handleKey(self: *DatePicker, key: Key) bool;

    /// A press on the arrow opens the calendar, one on a day takes it, and
    /// one elsewhere closes it. `field` and `popup` are the areas passed to
    /// `render` and `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *DatePicker, event: MouseEvent, field: Rect, popup: Rect) bool;

    pub fn cursorPosition(self: *const DatePicker, area: Rect) ?geometry.Position;

    pub fn render(self: DatePicker, area: Rect, buf: *Buffer) void;

    /// Where the calendar goes. Empty when it is closed.
    pub fn popupArea(self: DatePicker, field: Rect, screen: Rect) Rect;

    /// Draws the calendar. Call it after the rest of the frame.
    pub fn renderPopup(self: DatePicker, area: Rect, buf: *Buffer) void;
};
```
