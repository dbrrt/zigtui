# ThroughputChart

`ThroughputChart`: what comes in above a line and what goes out below it,
the newest at the right.

![ThroughputChart](../screenshots/throughput_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawThroughputChart(s: *Stage) !void {
    const in = try s.once(@as([46]f64, @splat(0)));
    const out = try s.once(@as([46]f64, @splat(0)));
    for (in, out, 0..) |*a, *b, i| {
        const t: f64 = @floatFromInt(i);
        a.* = 2.2e6 + 1.6e6 * @sin(t / 5) + 0.5e6 * @cos(t * 1.7);
        b.* = 0.9e6 + 0.5e6 * @cos(t / 4) + 0.3e6 * @sin(t * 2.3);
    }
    try s.widget(zui.net.ThroughputChart{ .received = in, .sent = out });
}
```

## Reference

From [`src/widget/throughput_chart.zig`](../../src/widget/throughput_chart.zig).

```zig
pub const ThroughputChart = struct {
    /// Bytes per second, the oldest first.
    received: []const f64 = &.{},
    sent: []const f64 = &.{},
    /// The value at both edges, or null for the highest one shown.
    max: ?f64 = null,
    show_labels: bool = true,
    style: Style = .{},
    received_style: Style = Style.default.withFg(.green),
    sent_style: Style = Style.default.withFg(.blue),
    label_style: Style = Style.default.withDim(),

    pub fn render(self: ThroughputChart, area: Rect, buf: *Buffer) void;
};
```
