# UartConsole

`UartConsole`: serial port monitor pairing baud/parity status bar,
timestamped `RX`/`TX` hex+ASCII frame split, and line-ending selector.

![UartConsole](../screenshots/uart_console.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawUartConsole(s: *Stage) !void {
    try s.widget(zui.sys.UartConsole{
        .port_spec = "/dev/ttyUSB0 115200 8N1",
        .frames = &.{
            .{ .timestamp_ms = 120, .dir = .tx, .ascii_payload = "PID:SET=62.5C", .hex_bytes = "50 49 44" },
            .{ .timestamp_ms = 128, .dir = .rx, .ascii_payload = "OK PWM=44%", .hex_bytes = "4F 4B 20" },
            .{ .timestamp_ms = 240, .dir = .rx, .ascii_payload = "ERR:THERM_OPEN", .hex_bytes = "45 52 52", .framing_err = true },
        },
    });
}
```

## Reference

From [`src/widget/uart_console.zig`](../../src/widget/uart_console.zig).

```zig
pub const UartConsole = struct {
    port_spec: []const u8 = "/dev/ttyUSB0 115200 8N1",
    line_ending: UartLineEnding = .crlf,
    frames: []const UartFrameRow = &.{},
    selected: usize = 0,
    line_ending_changed: ?UartLineEnding = null,
    show_hex: bool = true,
    show_timestamps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No UART serial frames captured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    rx_success_style: Style = Style.default.withFg(.green).withBold(),
    tx_info_style: Style = Style.default.withFg(.cyan).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    hex_accent_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn endingBadge(le: UartLineEnding) []const u8;

    pub fn dirTag(d: UartDirection) []const u8;

    pub fn errorCount(self: UartConsole) usize;

    pub fn takeLineEndingChange(self: *UartConsole) ?UartLineEnding;

    pub fn handleKey(self: *UartConsole, key: Key) bool;

    pub fn handleMouse(self: *UartConsole, event: MouseEvent, area: Rect) bool;

    pub fn render(self: UartConsole, area: Rect, buf: *Buffer) void;
};

pub const UartDirection = enum {
    rx,
    tx,
};

pub const UartLineEnding = enum(u8) {
    crlf = 0,
    lf = 1,
    cr = 2,
    raw_hex = 3,
};

pub const UartFrameRow = struct {
    timestamp_ms: u32 = 0,
    dir: UartDirection = .rx,
    ascii_payload: []const u8,
    hex_bytes: []const u8 = "",
    framing_err: bool = false,
};
```
