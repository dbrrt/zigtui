# SensorList

`SensorList`: temperatures, fans and voltages, each on its own scale with
the limit it should not reach and how far it went.

![SensorList](../screenshots/sensor_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSensorList(s: *Stage) !void {
    try s.widget(zui.sys.SensorList{
        .sensors = &.{
            .{ .name = "oven", .value = 212, .max = 300, .limit = 260, .peak = 241 },
            .{ .name = "fridge", .value = 7.4, .max = 12, .limit = 7, .peak = 8.1 },
            .{ .name = "freezer", .value = -18, .min = -30, .max = 0, .limit = -12, .peak = -15 },
            .{ .name = "dishwasher", .value = 66, .max = 90, .limit = 75, .peak = 71 },
            .{ .name = "fan", .value = 1450, .max = 3000, .unit = "rpm", .peak = 2600 },
        },
    });
}
```

## Reference

From [`src/widget/sensor_list.zig`](../../src/widget/sensor_list.zig).

```zig
pub const SensorList = struct {
    sensors: []const Sensor = &.{},
    offset: usize = 0,
    /// The part of the way to the limit from which on it is warm.
    warn_from: f64 = 0.85,
    focused: bool = false,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *SensorList, key: Key, area: Rect) bool;

    /// The wheel scrolls.
    pub fn handleMouse(self: *SensorList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SensorList, area: Rect, buf: *Buffer) void;
};

pub const Sensor = struct {
    name: []const u8,
    value: f64 = 0,
    min: f64 = 0,
    max: f64 = 100,
    /// From here on it is too much.
    limit: ?f64 = null,
    /// The highest one so far.
    peak: ?f64 = null,
    unit: []const u8 = "°C",
};
```
