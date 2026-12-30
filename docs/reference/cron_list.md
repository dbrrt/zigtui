# CronList

`CronList`: jobs that run at set times, with the hours of the day they run
in and how the last run went.

![CronList](../screenshots/cron_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCronList(s: *Stage) !void {
    const hourly = comptime blk: {
        var out: [24]u16 = undefined;
        for (&out, 0..) |*m, i| m.* = i * 60 + 5;
        break :blk out;
    };
    try s.widget(zui.ops.CronList{
        .now = 14 * 60 + 20,
        .selected = 1,
        .jobs = &.{
            .{ .name = "check fridge", .schedule = "5 * * * *", .minutes = &hourly, .last = .ok },
            .{ .name = "order fish", .schedule = "0 4 * * *", .minutes = &.{240}, .last = .failed },
            .{ .name = "print menu", .schedule = "30 10,17 * *", .minutes = &.{ 630, 1050 }, .last = .ok },
            .{ .name = "close books", .schedule = "0 23 * * *", .minutes = &.{1380}, .last = .ok },
            .{ .name = "water plants", .schedule = "0 8 * * 1", .minutes = &.{480}, .enabled = false },
        },
    });
}
```

## Reference

From [`src/widget/cron_list.zig`](../../src/widget/cron_list.zig).

```zig
pub const CronList = struct {
    jobs: []const CronJob = &.{},
    /// The minute of the day it is now.
    now: ?u16 = null,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    run_style: Style = Style.default.withFg(.blue),
    now_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { run: usize, toggle: usize, open: usize };

    /// What was asked for, once.
    pub fn takeRequest(self: *CronList) ?Request;

    /// Minutes until a job runs, today or tomorrow.
    pub fn untilNext(self: CronList, i: usize) ?u16;

    /// `r` runs a job now, Space turns it on or off, and Enter opens it.
    pub fn handleKey(self: *CronList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *CronList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CronList, area: Rect, buf: *Buffer) void;
};

pub const CronJob = struct {
    name: []const u8,
    /// Such as `0 */6 * * *`, or in words.
    schedule: []const u8 = "",
    /// The minutes of the day it starts at.
    minutes: []const u16 = &.{},
    last: enum { never, ok, failed, running } = .never,
    enabled: bool = true,
};
```
