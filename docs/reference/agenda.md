# Agenda

`Agenda`: what happens when, for one day or several next to each other.

![Agenda](../screenshots/agenda.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAgenda(s: *Stage) !void {
    try s.widget(zui.Agenda{
        .entries = &.{
            .{ .title = "Prep", .start = 10 * 60, .end = 12 * 60 },
            .{ .title = "Delivery", .start = 10 * 60 + 30, .end = 11 * 60 + 30 },
            .{ .title = "Lunch", .start = 12 * 60, .end = 14 * 60 },
            .{ .title = "Tasting", .start = 11 * 60, .end = 12 * 60 + 30, .day = 1 },
            .{ .title = "Staff meal", .start = 13 * 60, .end = 14 * 60, .day = 1 },
        },
        .days = &.{ "Thursday", "Friday" },
        .from = 10 * 60,
        .to = 15 * 60,
        .now = .{ .day = 1, .minute = 12 * 60 + 40 },
        .focused = true,
    });
}
```

## Reference

From [`src/widget/agenda.zig`](../../src/widget/agenda.zig).

```zig
pub const Agenda = struct {
    /// Sorted by start.
    entries: []const AgendaEntry,
    /// One heading per day.
    days: []const []const u8 = &.{""},
    /// Minutes since midnight of the first and the last row.
    from: u16 = 8 * 60,
    to: u16 = 20 * 60,
    row_minutes: u16 = 30,
    /// Draws a line at this time.
    now: ?struct { day: usize, minute: u16 } = null,
    selected: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    header_style: Style = Style.default.withBold(),
    time_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    text_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),
    now_style: Style = Style.default.withFg(.red),

    /// Entries past this many are not shown.
    pub const max_entries = 128;

    /// Up and Down go to the entry before or after on the same day, Left and
    /// Right to another day. Page Up and Down scroll. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *Agenda, key: Key, area: Rect) bool;

    /// A left press selects an entry and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *Agenda, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Agenda, area: Rect, buf: *Buffer) void;
};

pub const AgendaEntry = struct {
    title: []const u8,
    /// Minutes since midnight.
    start: u16,
    end: u16,
    /// Index of the day it is on.
    day: usize = 0,
    /// Without a background it gets a color by its index.
    style: Style = .{},
};
```
