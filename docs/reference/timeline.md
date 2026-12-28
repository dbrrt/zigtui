# Timeline

`Timeline`: events one below the other, along a line.

![Timeline](../screenshots/timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTimeline(s: *Stage) !void {
    try s.widget(zui.Timeline{ .events = &.{
        .{ .time = "19:04", .title = .{ .text = "Order sent" }, .detail = .{ .text = "2 Ramen and a tea" }, .level = .info },
        .{ .time = "19:09", .title = .{ .text = "Out of noodles" }, .detail = .{ .text = "Swapped for udon" }, .level = .warning },
        .{ .time = "19:21", .title = .{ .text = "Served" }, .level = .success },
        .{ .time = "19:58", .title = .{ .text = "Paid" }, .level = .success },
    } });
}
```

## Reference

From [`src/widget/timeline.zig`](../../src/widget/timeline.zig).

```zig
pub const Timeline = struct {
    events: []const TimelineEvent,
    /// First visible event.
    offset: usize = 0,
    focused: bool = true,
    /// Columns for the times, 0 for as many as the longest takes.
    time_width: u16 = 0,
    /// Blank rows between events.
    gap: u16 = 0,
    /// One sign for all events. Without it, those with a level have the sign
    /// of the level.
    symbol: ?[]const u8 = null,
    time_style: Style = Style.default.withDim(),
    title_style: Style = .{},
    detail_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Rows needed at this width.
    pub fn lineCount(self: *const Timeline, width: u16) usize;

    /// Up, Down, paging, Home and End scroll by event. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *Timeline, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *Timeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Timeline, area: Rect, buf: *Buffer) void;
};

pub const TimelineEvent = struct {
    /// Already written out, such as "19:04".
    time: []const u8 = "",
    title: Content,
    /// Wrapped under the title.
    detail: ?Content = null,
    level: Level = .neutral,
};
```
