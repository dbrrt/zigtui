# FpuStateCard

`FpuStateCard`: floating-point control/status flags (`NaN`, `denorm`,
`overflow`, rounding mode) and scalar FP register table.

![FpuStateCard](../screenshots/fpu_state_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFpuStateCard(s: *Stage) !void {
    try s.widget(zui.dev.FpuStateCard{
        .title = "FPCR / MXCSR",
        .rounding = .nearest_even,
        .flag_inexact = true,
        .flag_underflow = true,
        .registers = &.{
            .{ .name = "d0", .value = 62.5, .hex_bits = 0x404f400000000000, .dirty = true },
            .{ .name = "d1", .value = 3.141593, .hex_bits = 0x400921fb54442d18, .dirty = false },
            .{ .name = "d2", .value = 0.000125, .hex_bits = 0x3f20624dd2f1a9fc, .dirty = true },
            .{ .name = "d3", .value = 180.75, .hex_bits = 0x4066980000000000, .dirty = false },
        },
    });
}
```

## Reference

From [`src/widget/fpu_state_card.zig`](../../src/widget/fpu_state_card.zig).

```zig
pub const FpuStateCard = struct {
    title: []const u8 = "FPCR / MXCSR",
    rounding: FpRoundingMode = .nearest_even,
    flag_invalid: bool = false,
    flag_denorm: bool = false,
    flag_div_zero: bool = false,
    flag_overflow: bool = false,
    flag_underflow: bool = false,
    flag_inexact: bool = false,
    registers: []const FpScalarReg = &.{},
    selected: usize = 0,
    clear_requested: bool = false,
    show_flags: bool = true,
    show_hex: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    raised_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_muted_style: Style = Style.default.withDim(),
    round_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    reg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roundingLabel(r: FpRoundingMode) []const u8;

    pub fn raisedCount(self: FpuStateCard) u8;

    pub fn takeClear(self: *FpuStateCard) bool;

    pub fn handleKey(self: *FpuStateCard, key: Key) bool;

    pub fn handleMouse(self: *FpuStateCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FpuStateCard, area: Rect, buf: *Buffer) void;
};

pub const FpRoundingMode = enum(u8) {
    nearest_even = 0,
    toward_zero = 1,
    down_neg_inf = 2,
    up_pos_inf = 3,
};

pub const FpScalarReg = struct {
    name: []const u8,
    value: f64 = 0.0,
    hex_bits: u64 = 0,
    dirty: bool = false,
};
```
