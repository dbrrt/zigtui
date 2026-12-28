# Calendar

`Calendar`: a month to pick a day from.

![Calendar](../screenshots/calendar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCalendar(s: *Stage) !void {
    try s.widget(zui.Calendar{ .cursor = .init(2027, 3, 18), .selected = .init(2027, 3, 11), .today = .init(2027, 3, 9), .marked = &.{ .init(2027, 3, 5), .init(2027, 3, 24) }, .focused = true });
}
```

## Reference

From [`src/widget/calendar.zig`](../../src/widget/calendar.zig).

```zig
pub const Calendar = struct {
    /// The day the cursor is on. Its month is the one shown.
    cursor: Date,
    selected: ?Date = null,
    today: ?Date = null,
    /// Days with something on them.
    marked: []const Date = &.{},
    /// First and last day of a range to show.
    range: ?[2]Date = null,
    /// Days that can be picked.
    min: ?Date = null,
    max: ?Date = null,
    first_weekday: Weekday = .monday,
    focused: bool = false,
    month_names: [12][]const u8 = .{ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
    /// From Monday on, two columns each.
    weekday_names: [7][]const u8 = .{ "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" },
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    header_style: Style = Style.default.withDim(),
    /// Days of other months and those that cannot be picked.
    disabled_style: Style = Style.default.withDim(),
    marked_style: Style = Style.default.withFg(.yellow).withBold(),
    today_style: Style = Style.default.withUnderline(),
    range_style: Style = Style.default.withBg(.bright_black).withUnderline(),
    selected_style: Style = Style.default.withReverse(),
    /// The cursor, when it is not on the selected day.
    focused_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold().withUnderline(),

    pub const width = 20;

    pub const height = 8;

    /// Arrows go by day and by week, Page Up and Down by month, Home and End
    /// to the ends of the month, and Enter or Space selects. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Calendar, key: Key) bool;

    /// A left press selects a day, or goes to another month on the arrows.
    /// The wheel goes by month. Returns whether the event was consumed.
    pub fn handleMouse(self: *Calendar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Calendar, area: Rect, buf: *Buffer) void;
};
```
