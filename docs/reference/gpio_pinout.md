# GpioPinout

`GpioPinout`: dual-row 40-pin / MCU header diagram displaying `IN`/`OUT`/
`PWM`/`I2C`/`SPI` pin mux modes, pull resistors, and live logic levels.

![GpioPinout](../screenshots/gpio_pinout.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGpioPinout(s: *Stage) !void {
    try s.widget(zui.sys.GpioPinout{
        .title = "Smoker MCU Header (J8)",
        .pairs = &.{
            .{ .left_pin = 3, .left_name = "SDA1", .left_mode = .i2c, .left_pull = .pull_up, .left_high = true, .right_pin = 4, .right_name = "5V0", .right_mode = .power_gnd, .right_high = true },
            .{ .left_pin = 11, .left_name = "DOOR", .left_mode = .gpio_in, .left_pull = .pull_up, .left_high = true, .right_pin = 12, .right_name = "FAN", .right_mode = .pwm, .right_high = true },
            .{ .left_pin = 19, .left_name = "MOSI", .left_mode = .spi, .left_high = false, .right_pin = 20, .right_name = "RELAY", .right_mode = .gpio_out, .right_pull = .pull_down },
        },
    });
}
```

## Reference

From [`src/widget/gpio_pinout.zig`](../../src/widget/gpio_pinout.zig).

```zig
pub const GpioPinout = struct {
    title: []const u8 = "GPIO Header Pinout (J8)",
    pairs: []const GpioHeaderPairRow = &.{},
    selected: usize = 0,
    toggle_pin_requested: ?usize = null,
    show_modes: bool = true,
    show_pulls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GPIO header pin pairs defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green).withBold(),
    bus_info_style: Style = Style.default.withFg(.cyan).withBold(),
    pwm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    power_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeTag(m: GpioPinMode) []const u8;

    pub fn pullGlyph(p: GpioPullKind) []const u8;

    pub fn highPinCount(self: GpioPinout) usize;

    pub fn takeTogglePin(self: *GpioPinout) ?usize;

    pub fn handleKey(self: *GpioPinout, key: Key) bool;

    pub fn handleMouse(self: *GpioPinout, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GpioPinout, area: Rect, buf: *Buffer) void;
};

pub const GpioPinMode = enum {
    gpio_in,
    gpio_out,
    pwm,
    i2c,
    spi,
    power_gnd,
};

pub const GpioPullKind = enum {
    none,
    pull_up,
    pull_down,
};

pub const GpioHeaderPairRow = struct {
    left_pin: u8 = 1,
    left_name: []const u8,
    left_mode: GpioPinMode = .gpio_in,
    left_pull: GpioPullKind = .none,
    left_high: bool = false,
    right_pin: u8 = 2,
    right_name: []const u8,
    right_mode: GpioPinMode = .gpio_out,
    right_pull: GpioPullKind = .none,
    right_high: bool = false,
};
```
