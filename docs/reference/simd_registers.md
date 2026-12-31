# SimdRegisters

`SimdRegisters`: vector register inspector (`XMM`/`YMM`/`ZMM`/`NEON`)
switchable across `u8`, `i32`, `f32`, and `f64` lane views.

![SimdRegisters](../screenshots/simd_registers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSimdRegisters(s: *Stage) !void {
    try s.widget(zui.dev.SimdRegisters{
        .isa_label = "NEON v128",
        .mode = .f32x4,
        .registers = &.{
            .{ .name = "v0", .f32_lanes = .{ 62.50, 63.10, 63.80, 64.25 }, .changed_mask = 0b0101 },
            .{ .name = "v1", .f32_lanes = .{ 1.02, 0.98, 1.05, 1.01 }, .changed_mask = 0b0010 },
            .{ .name = "v2", .f32_lanes = .{ 0.00, 0.00, 12.40, 18.75 }, .changed_mask = 0b1000 },
            .{ .name = "v3", .f32_lanes = .{ 250.0, 250.0, 250.0, 250.0 }, .changed_mask = 0b0000 },
        },
    });
}
```

## Reference

From [`src/widget/simd_registers.zig`](../../src/widget/simd_registers.zig).

```zig
pub const SimdRegisters = struct {
    isa_label: []const u8 = "NEON v128",
    mode: SimdLaneMode = .f32x4,
    registers: []const SimdRegRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SIMD registers available",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    mode_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    reg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    zero_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeLabel(m: SimdLaneMode) []const u8;

    pub fn takeInspect(self: *SimdRegisters) ?usize;

    pub fn handleKey(self: *SimdRegisters, key: Key) bool;

    pub fn handleMouse(self: *SimdRegisters, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SimdRegisters, area: Rect, buf: *Buffer) void;
};

pub const SimdLaneMode = enum(u8) {
    f32x4 = 0,
    i32x4 = 1,
    f64x2 = 2,
    u8x16 = 3,
};

pub const SimdRegRow = struct {
    name: []const u8,
    f32_lanes: [4]f32 = .{ 0, 0, 0, 0 },
    i32_lanes: [4]i32 = .{ 0, 0, 0, 0 },
    f64_lanes: [2]f64 = .{ 0, 0 },
    u8_lanes: [8]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    changed_mask: u4 = 0,
};
```
