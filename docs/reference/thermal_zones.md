# ThermalZones

`ThermalZones`: chassis thermal zones, trip-point thresholds, thermal
throttling alerts, and fan PWM duty-cycle telemetry.

![ThermalZones](../screenshots/thermal_zones.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawThermalZones(s: *Stage) !void {
    try s.widget(zui.sys.ThermalZones{
        .title = "Kitchen Server Thermals",
        .zones = &.{
            .{ .zone_name = "x86_pkg_temp", .temp_c = 88, .trip_c = 95, .fan_rpm = 3850, .pwm_pct = 92, .state = .warm_trip },
            .{ .zone_name = "nvme_ledger", .temp_c = 51, .trip_c = 75, .fan_rpm = 2100, .pwm_pct = 48, .state = .cool },
            .{ .zone_name = "pch_ambient", .temp_c = 44, .trip_c = 80, .fan_rpm = 1450, .pwm_pct = 35, .state = .cool },
        },
    });
}
```

## Reference

From [`src/widget/thermal_zones.zig`](../../src/widget/thermal_zones.zig).

```zig
pub const ThermalZones = struct {
    title: []const u8 = "Thermal Zones & Fan PWM",
    zones: []const ThermalZoneRow = &.{},
    selected: usize = 0,
    boost_fan_requested: ?usize = null,
    show_trip: bool = true,
    show_fan_pwm: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No thermal zones exposed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cool_success_style: Style = Style.default.withFg(.green).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    throttle_danger_style: Style = Style.default.withFg(.red).withBold(),
    pwm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: ThermalState) []const u8;

    pub fn hotCount(self: ThermalZones) usize;

    pub fn takeFanBoost(self: *ThermalZones) ?usize;

    pub fn handleKey(self: *ThermalZones, key: Key) bool;

    pub fn handleMouse(self: *ThermalZones, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ThermalZones, area: Rect, buf: *Buffer) void;
};

pub const ThermalState = enum {
    cool,
    warm_trip,
    throttling,
};

pub const ThermalZoneRow = struct {
    zone_name: []const u8,
    temp_c: i16 = 40,
    trip_c: i16 = 85,
    fan_rpm: u16 = 0,
    pwm_pct: u8 = 0,
    state: ThermalState = .cool,
};
```
