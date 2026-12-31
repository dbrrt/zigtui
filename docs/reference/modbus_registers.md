# ModbusRegisters

`ModbusRegisters`: Modbus RTU/TCP coils, discrete inputs, input registers,
and holding registers inspector decoding engineering units and endianness.

![ModbusRegisters](../screenshots/modbus_registers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawModbusRegisters(s: *Stage) !void {
    try s.widget(zui.sys.ModbusRegisters{
        .slave_title = "Deck Oven PLC (Modbus #2)",
        .registers = &.{
            .{ .table = .holding_4x, .reg_addr = 40001, .name = "hearth_set", .raw_hex = "0x0960", .scaled_val = "240.0C" },
            .{ .table = .input_3x, .reg_addr = 30012, .name = "steam_bar", .raw_hex = "0x014A", .scaled_val = "3.30bar", .endian = .mid_badc },
            .{ .table = .coil_0x, .reg_addr = 18, .name = "damper_open", .raw_hex = "0xFF00", .scaled_val = "ON", .crc_err = true },
        },
    });
}
```

## Reference

From [`src/widget/modbus_registers.zig`](../../src/widget/modbus_registers.zig).

```zig
pub const ModbusRegisters = struct {
    slave_title: []const u8 = "Modbus RTU/TCP (unit #1)",
    registers: []const ModbusRegisterRow = &.{},
    selected: usize = 0,
    write_reg_requested: ?usize = null,
    show_raw_hex: bool = true,
    show_endian: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Modbus registers polled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green).withBold(),
    holding_info_style: Style = Style.default.withFg(.cyan),
    coil_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crc_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tableTag(t: ModbusTableKind) []const u8;

    pub fn endianTag(e: ModbusEndianKind) []const u8;

    pub fn crcErrorCount(self: ModbusRegisters) usize;

    pub fn takeWriteReg(self: *ModbusRegisters) ?usize;

    pub fn handleKey(self: *ModbusRegisters, key: Key) bool;

    pub fn handleMouse(self: *ModbusRegisters, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ModbusRegisters, area: Rect, buf: *Buffer) void;
};

pub const ModbusTableKind = enum {
    coil_0x,
    discrete_1x,
    input_3x,
    holding_4x,
};

pub const ModbusEndianKind = enum {
    be_abcd,
    le_dcba,
    mid_badc,
};

pub const ModbusRegisterRow = struct {
    table: ModbusTableKind = .holding_4x,
    reg_addr: u16 = 40001,
    name: []const u8,
    raw_hex: []const u8,
    scaled_val: []const u8,
    endian: ModbusEndianKind = .be_abcd,
    crc_err: bool = false,
};
```
