# OnCallSchedule

`OnCallSchedule`: who is on call when, a row for each person and a line
where now is.

![OnCallSchedule](../screenshots/on_call_schedule.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOnCallSchedule(s: *Stage) !void {
    try s.widget(zui.ops.OnCallSchedule{
        .days = &.{ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" },
        .now = 57,
        .shifts = &.{
            .{ .person = "Ada", .start = 8, .hours = 40 },
            .{ .person = "Grace", .start = 48, .hours = 36 },
            .{ .person = "Linus", .start = 84, .hours = 36 },
            .{ .person = "Ada", .start = 120, .hours = 24 },
            .{ .person = "Margaret", .start = 144, .hours = 24 },
        },
    });
}
```

## Reference

From [`src/widget/on_call_schedule.zig`](../../src/widget/on_call_schedule.zig).

```zig
pub const OnCallSchedule = struct {
    /// Ordered by their start.
    shifts: []const OnCallShift = &.{},
    /// Names of the days from the start on.
    days: []const []const u8 = &.{},
    /// In hours from the start.
    now: ?u32 = null,
    name_width: u16 = 10,
    style: Style = .{},
    heading_style: Style = Style.default.withDim(),
    shift_style: Style = Style.default.withFg(.blue),
    active_style: Style = Style.default.withFg(.green).withBold(),
    now_style: Style = Style.default.withFg(.red),
    line_style: Style = Style.default.withDim(),

    /// The shift that covers an hour.
    pub fn at(self: OnCallSchedule, hour: u32) ?usize;

    pub fn render(self: OnCallSchedule, area: Rect, buf: *Buffer) void;
};

pub const OnCallShift = struct {
    person: []const u8,
    /// In hours from the start of the schedule.
    start: u32,
    hours: u32,
};
```
