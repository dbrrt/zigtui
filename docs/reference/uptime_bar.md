# UptimeBar

`UptimeBar`: how services did over the last days, with one tick for each
day and the share of the time they were up.

![UptimeBar](../screenshots/uptime_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawUptimeBar(s: *Stage) !void {
    const days = struct {
        fn of(comptime bad: []const struct { usize, f32 }) [42]f32 {
            var out: [42]f32 = @splat(1);
            for (bad) |b| out[b[0]] = b[1];
            return out;
        }
    };
    try s.widget(zui.ops.UptimeBar{ .services = &.{
        .{ .name = "orders", .days = &comptime days.of(&.{ .{ 9, 0.98 }, .{ 30, 0.71 }, .{ 31, 0.97 } }) },
        .{ .name = "menu", .days = &comptime days.of(&.{}) },
        .{ .name = "payments", .days = &comptime days.of(&.{ .{ 3, 0.99 }, .{ 17, 0.99 }, .{ 40, 0.88 } }) },
        .{ .name = "table map", .days = &comptime days.of(&.{ .{ 0, -1 }, .{ 1, -1 }, .{ 2, -1 }, .{ 3, -1 }, .{ 4, -1 } }) },
    } });
}
```

## Reference

From [`src/widget/uptime_bar.zig`](../../src/widget/uptime_bar.zig).

```zig
pub const UptimeBar = struct {
    services: []const UptimeService = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Days from this on are good, and those below `bad_below` are bad.
    good_from: f32 = 0.999,
    bad_below: f32 = 0.95,
    focused: bool = false,
    style: Style = .{},
    good_style: Style = Style.default.withFg(.green),
    poor_style: Style = Style.default.withFg(.yellow),
    bad_style: Style = Style.default.withFg(.red),
    empty_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The share of the days with data, or null when there are none.
    pub fn uptime(service: UptimeService) ?f64;

    /// The arrow and paging keys move.
    pub fn handleKey(self: *UptimeBar, key: Key, area: Rect) bool;

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *UptimeBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: UptimeBar, area: Rect, buf: *Buffer) void;
};

pub const UptimeService = struct {
    name: []const u8,
    /// For each day how much of it was up, 0 to 1, the latest last. Below 0
    /// is a day without data.
    days: []const f32 = &.{},
};
```
