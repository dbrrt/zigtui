# I2cAddressGrid

`I2cAddressGrid`: `0x03..0x77` 7-bit I2C bus scan matrix (`i2cdetect`)
highlighting ACKed addresses, kernel-bound `UU` slots, and sensor part names.

![I2cAddressGrid](../screenshots/i2c_address_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawI2cAddressGrid(s: *Stage) !void {
    try s.widget(zui.sys.I2cAddressGrid{
        .bus_title = "I2C Bus #1 (i2cdetect)",
        .devices = &.{
            .{ .addr_hex = 0x48, .row_grid = "48 49 --", .part_name = "TMP117-Oven", .bus_khz = 400, .state = .acked },
            .{ .addr_hex = 0x68, .row_grid = "UU -- --", .part_name = "DS3231-RTC", .bus_khz = 400, .state = .kernel_bound_uu },
            .{ .addr_hex = 0x76, .row_grid = "-- 76 77", .part_name = "BME280-Cellar", .bus_khz = 100, .state = .acked },
        },
    });
}
```

## Reference

From [`src/widget/i2c_address_grid.zig`](../../src/widget/i2c_address_grid.zig).

```zig
pub const I2cAddressGrid = struct {
    bus_title: []const u8 = "I2C Bus Scan (i2cdetect -y 1)",
    devices: []const I2cDeviceRow = &.{},
    selected: usize = 0,
    probe_addr_requested: ?usize = null,
    show_grid_slice: bool = true,
    show_bus_khz: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No I2C addresses ACKed on bus",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ack_success_style: Style = Style.default.withFg(.green).withBold(),
    bound_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    grid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: I2cSlotState) []const u8;

    pub fn ackedCount(self: I2cAddressGrid) usize;

    pub fn takeProbeAddr(self: *I2cAddressGrid) ?usize;

    pub fn handleKey(self: *I2cAddressGrid, key: Key) bool;

    pub fn handleMouse(self: *I2cAddressGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: I2cAddressGrid, area: Rect, buf: *Buffer) void;
};

pub const I2cSlotState = enum {
    acked,
    kernel_bound_uu,
    reserved,
    nack_timeout,
};

pub const I2cDeviceRow = struct {
    addr_hex: u8 = 0x48,
    row_grid: []const u8 = "-- 48 -- --",
    part_name: []const u8,
    bus_khz: u16 = 400,
    state: I2cSlotState = .acked,
};
```
