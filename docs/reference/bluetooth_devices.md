# BluetoothDevices

`BluetoothDevices`: paired and discovered Bluetooth controllers and
peripherals showing codec/profile, RSSI dBm, battery `%`, and link toggle.

![BluetoothDevices](../screenshots/bluetooth_devices.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBluetoothDevices(s: *Stage) !void {
    try s.widget(zui.sys.BluetoothDevices{
        .title = "Kitchen BLE Peripherals",
        .devices = &.{
            .{ .device_name = "SousVide-Probe", .profile_codec = "BLE", .rssi_dbm = -49, .battery_pct = 18, .state = .connected },
            .{ .device_name = "Scale-Gram01", .profile_codec = "GATT", .rssi_dbm = -58, .battery_pct = 86, .state = .connected },
            .{ .device_name = "Patio-ChitBT", .profile_codec = "SPP", .rssi_dbm = -74, .battery_pct = 62, .state = .paired_idle },
        },
    });
}
```

## Reference

From [`src/widget/bluetooth_devices.zig`](../../src/widget/bluetooth_devices.zig).

```zig
pub const BluetoothDevices = struct {
    title: []const u8 = "Bluetooth Peripherals (hci0)",
    devices: []const BtDeviceRow = &.{},
    selected: usize = 0,
    connect_toggle_requested: ?usize = null,
    show_rssi: bool = true,
    show_battery: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Bluetooth devices discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    connected_success_style: Style = Style.default.withFg(.green).withBold(),
    paired_info_style: Style = Style.default.withFg(.cyan),
    low_batt_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    discovered_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: BtLinkState) []const u8;

    pub fn connectedCount(self: BluetoothDevices) usize;

    pub fn takeConnectToggle(self: *BluetoothDevices) ?usize;

    pub fn handleKey(self: *BluetoothDevices, key: Key) bool;

    pub fn handleMouse(self: *BluetoothDevices, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BluetoothDevices, area: Rect, buf: *Buffer) void;
};

pub const BtLinkState = enum {
    connected,
    paired_idle,
    discovered,
};

pub const BtDeviceRow = struct {
    device_name: []const u8,
    profile_codec: []const u8 = "BLE",
    rssi_dbm: i16 = -55,
    battery_pct: u8 = 100,
    has_battery: bool = true,
    state: BtLinkState = .connected,
};
```
