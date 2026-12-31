# CanBusMonitor

`CanBusMonitor`: live CAN 2.0 / CAN-FD frame table grouped by arbitration ID
displaying cycle period `ms`, byte-change highlights, and decoded DBC signals.

![CanBusMonitor](../screenshots/can_bus_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCanBusMonitor(s: *Stage) !void {
    try s.widget(zui.sys.CanBusMonitor{
        .iface_title = "Food-Truck CAN-FD (can0)",
        .frames = &.{
            .{ .arb_id_hex = "0x18F", .proto = .can_fd, .dlc = 8, .payload_hex = "14 A2 08 FF", .dbc_signal = "2180rpm", .period_ms = 10, .changed = true },
            .{ .arb_id_hex = "0x241", .proto = .can_2a, .dlc = 6, .payload_hex = "01 94 00 3C", .dbc_signal = "-18.2C", .period_ms = 50 },
            .{ .arb_id_hex = "0x310", .proto = .can_2a, .dlc = 4, .payload_hex = "32 64 01 00", .dbc_signal = "51.8V", .period_ms = 100, .changed = true },
        },
    });
}
```

## Reference

From [`src/widget/can_bus_monitor.zig`](../../src/widget/can_bus_monitor.zig).

```zig
pub const CanBusMonitor = struct {
    iface_title: []const u8 = "CAN Bus Monitor (can0 @ 500k)",
    frames: []const CanArbFrameRow = &.{},
    selected: usize = 0,
    replay_frame_requested: ?usize = null,
    show_dbc: bool = true,
    show_period: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CAN / CAN-FD frames received",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    steady_success_style: Style = Style.default.withFg(.green),
    fd_info_style: Style = Style.default.withFg(.cyan).withBold(),
    dbc_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoTag(p: CanBusProto) []const u8;

    pub fn changedCount(self: CanBusMonitor) usize;

    pub fn takeReplayFrame(self: *CanBusMonitor) ?usize;

    pub fn handleKey(self: *CanBusMonitor, key: Key) bool;

    pub fn handleMouse(self: *CanBusMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CanBusMonitor, area: Rect, buf: *Buffer) void;
};

pub const CanBusProto = enum {
    can_2a,
    can_2b_ext,
    can_fd,
};

pub const CanArbFrameRow = struct {
    arb_id_hex: []const u8,
    proto: CanBusProto = .can_2a,
    dlc: u8 = 8,
    payload_hex: []const u8,
    dbc_signal: []const u8 = "",
    period_ms: u16 = 10,
    changed: bool = false,
};
```
