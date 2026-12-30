# QuotaBars

`QuotaBars`: how much of something is used and how much is reserved, up
to a limit.

![QuotaBars](../screenshots/quota_bars.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQuotaBars(s: *Stage) !void {
    try s.widget(zui.ops.QuotaBars{ .quotas = &.{
        .{ .name = "burners", .used = 5, .reserved = 6, .limit = 8 },
        .{ .name = "fridge", .used = 840, .reserved = 700, .limit = 1000, .unit = "l" },
        .{ .name = "plates", .used = 212, .reserved = 260, .limit = 400 },
        .{ .name = "waiters", .used = 7, .reserved = 6, .limit = 6 },
    } });
}
```

## Reference

From [`src/widget/quota_bars.zig`](../../src/widget/quota_bars.zig).

```zig
pub const QuotaBars = struct {
    quotas: []const Quota = &.{},
    offset: usize = 0,
    /// From this part on it is nearly used up.
    warn_from: f64 = 0.8,
    focused: bool = false,
    style: Style = .{},
    used_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    reserved_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *QuotaBars, key: Key, area: Rect) bool;

    /// The wheel scrolls.
    pub fn handleMouse(self: *QuotaBars, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QuotaBars, area: Rect, buf: *Buffer) void;
};

pub const Quota = struct {
    name: []const u8,
    used: f64 = 0,
    /// More than is used, or used without being reserved.
    reserved: f64 = 0,
    limit: f64 = 0,
    unit: []const u8 = "",
};
```
