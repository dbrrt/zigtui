# CronBuilder

`CronBuilder`: five-field cron schedule editor with keyboard/mouse preset
stepping, plain-English summary, and the next five run timestamps.

![CronBuilder](../screenshots/cron_builder.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCronBuilder(s: *Stage) !void {
    try s.widget(zui.CronBuilder{
        .minute = "30",
        .hour = "5",
        .day = "*",
        .month = "*",
        .weekday = "2-6",
        .active_field = .hour,
    });
}
```

## Reference

From [`src/widget/cron_builder.zig`](../../src/widget/cron_builder.zig).

```zig
pub const CronBuilder = struct {
    minute: []const u8 = "0",
    hour: []const u8 = "9",
    day: []const u8 = "*",
    month: []const u8 = "*",
    weekday: []const u8 = "1-5",
    active_field: CronField = .minute,
    /// UTC epoch seconds from which upcoming runs are calculated (`2025-04-01 00:00` default).
    from_epoch_s: i64 = 1_743_465_600,
    focused: bool = true,
    style: Style = .{},
    field_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    summary_success_style: Style = Style.default.withFg(.green),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *CronBuilder, key: Key) bool;

    pub fn handleMouse(self: *CronBuilder, event: MouseEvent, area: Rect) bool;

    pub fn isValid(self: CronBuilder) bool;

    /// Writes a concise plain-English summary of the schedule into `out`.
    pub fn summarize(self: CronBuilder, out: []u8) []const u8;

    pub fn render(self: CronBuilder, area: Rect, buf: *Buffer) void;
};

pub const CronField = enum(u3) { minute = 0, hour = 1, day = 2, month = 3, weekday = 4 };
```
