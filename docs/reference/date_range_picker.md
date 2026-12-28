# DateRangePicker

`DateRangePicker`: a first and a last day, with presets.

![DateRangePicker](../screenshots/date_range_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDateRangePicker(s: *Stage) !void {
    try s.widget(zui.DateRangePicker{ .calendar = .{ .cursor = .init(2027, 3, 18), .today = .init(2027, 3, 18) }, .start = .init(2027, 3, 12), .end = .init(2027, 3, 18), .focused = true });
}
```

## Reference

From [`src/widget/date_range_picker.zig`](../../src/widget/date_range_picker.zig).

```zig
pub const DateRangePicker = struct {
    /// Its cursor is where picking starts.
    calendar: Calendar,
    start: ?Date = null,
    end: ?Date = null,
    /// Keys 1 to 9 take the first ones. They need `calendar.today`.
    presets: []const Preset = &default_presets,
    focused: bool = false,
    label_style: Style = .{},
    key_style: Style = Style.default.withDim(),
    value_style: Style = Style.default.withBold(),
    placeholder_style: Style = Style.default.withDim(),

    /// Days counted from today, such as -6 and 0 for the last 7 days.
    pub const Preset = struct { name: []const u8, from: i32, to: i32 };

    pub const default_presets = [_]Preset{
        .{ .name = "Today", .from = 0, .to = 0 },
        .{ .name = "Yesterday", .from = -1, .to = -1 },
        .{ .name = "Last 7 days", .from = -6, .to = 0 },
        .{ .name = "Last 30 days", .from = -29, .to = 0 },
    };

    /// Both ends, or null until both are picked.
    pub fn value(self: *const DateRangePicker) ?[2]Date;

    pub fn takePreset(self: *DateRangePicker, i: usize) void;

    /// As in `Calendar`: the first Enter picks one end and the second the
    /// other. Escape starts over. Returns whether the key was consumed.
    pub fn handleKey(self: *DateRangePicker, key: Key) bool;

    /// A left press picks a day or a preset. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *DateRangePicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DateRangePicker, area: Rect, buf: *Buffer) void;
};
```
