# BatteryMeter

`BatteryMeter`: how full a battery is, whether it charges, and how long it
takes to be full or empty. One row, or three with a frame.

![BatteryMeter](../screenshots/battery_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBatteryMeter(s: *Stage) !void {
    try s.widget(zui.sys.BatteryMeter{ .level = 0.72, .state = .charging, .remaining_ms = 2_460_000, .watts = 31.4 });
}
```

## Reference

From [`src/widget/battery_meter.zig`](../../src/widget/battery_meter.zig).

```zig
pub const BatteryMeter = struct {
    /// From 0 to 1.
    level: f64 = 0,
    state: enum { discharging, charging, full, idle } = .discharging,
    /// Until it is empty, or full while it charges.
    remaining_ms: ?u64 = null,
    /// Positive or negative, in watts.
    watts: ?f64 = null,
    low_from: f64 = 0.2,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    low_style: Style = Style.default.withFg(.red),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: BatteryMeter, area: Rect, buf: *Buffer) void;
};
```
