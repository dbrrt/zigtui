# RateLimitMeter

`RateLimitMeter`: API token-bucket and sliding-window quota bars with
remaining capacity, reset timer, and throttled rejection counts.

![RateLimitMeter](../screenshots/rate_limit_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRateLimitMeter(s: *Stage) !void {
    try s.widget(zui.net.RateLimitMeter{
        .buckets = &.{
            .{ .name = "pos-orders", .remaining = 840, .limit = 1_000, .reset_ms = 22_000 },
            .{ .name = "delivery-hook", .remaining = 110, .limit = 500, .reset_ms = 9_000 },
            .{ .name = "refund-api", .remaining = 0, .limit = 60, .reset_ms = 41_000, .throttled = 18 },
        },
    });
}
```

## Reference

From [`src/widget/rate_limit_meter.zig`](../../src/widget/rate_limit_meter.zig).

```zig
pub const RateLimitMeter = struct {
    buckets: []const RateBucket = &.{},
    show_throttled: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: RateLimitMeter, area: Rect, buf: *Buffer) void;
};

pub const RateBucket = struct {
    name: []const u8,
    remaining: u64 = 0,
    limit: u64 = 100,
    reset_ms: u64 = 0,
    throttled: u32 = 0,
};
```
