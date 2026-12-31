# InputDevicesList

`InputDevicesList`: keyboards, pointers, gamepads, and touchscreens
(`evdev`/HID) displaying polling rate, repeat settings, and live key state.

![InputDevicesList](../screenshots/input_devices_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawInputDevicesList(s: *Stage) !void {
    try s.widget(zui.sys.InputDevicesList{
        .title = "Station HID Nodes (evdev)",
        .devices = &.{
            .{ .event_node = "ev0", .device_name = "Expo-BumpBar", .kind = .keyboard, .poll_hz = 1000, .live_keys = "BUMP", .grabbed = true },
            .{ .event_node = "ev1", .device_name = "POS-CapTouch", .kind = .touchscreen, .poll_hz = 240, .live_keys = "TAP" },
            .{ .event_node = "ev3", .device_name = "USB-Barcode", .kind = .keyboard, .poll_hz = 500, .live_keys = "IDLE" },
        },
    });
}
```

## Reference

From [`src/widget/input_devices_list.zig`](../../src/widget/input_devices_list.zig).

```zig
pub const InputDevicesList = struct {
    title: []const u8 = "Input Devices (evdev/HID)",
    devices: []const HidInputRow = &.{},
    selected: usize = 0,
    test_grab_requested: ?usize = null,
    show_poll_hz: bool = true,
    show_live_state: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No evdev/HID input nodes attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    grabbed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    live_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: HidDeviceKind) []const u8;

    pub fn grabbedCount(self: InputDevicesList) usize;

    pub fn takeTestGrab(self: *InputDevicesList) ?usize;

    pub fn handleKey(self: *InputDevicesList, key: Key) bool;

    pub fn handleMouse(self: *InputDevicesList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: InputDevicesList, area: Rect, buf: *Buffer) void;
};

pub const HidDeviceKind = enum {
    keyboard,
    pointer,
    gamepad,
    touchscreen,
};

pub const HidInputRow = struct {
    event_node: []const u8,
    device_name: []const u8,
    kind: HidDeviceKind = .keyboard,
    poll_hz: u16 = 1000,
    live_keys: []const u8 = "",
    grabbed: bool = false,
};
```
