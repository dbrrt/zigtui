# BitfieldView

`BitfieldView`: hardware or flags register breakdown showing hex value,
nibble-grouped binary bits, bit slices, and decoded enum names.

![BitfieldView](../screenshots/bitfield_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBitfieldView(s: *Stage) !void {
    try s.widget(zui.dev.BitfieldView{
        .register_name = "OVEN_CTRL",
        .bit_width = 8,
        .value = 0b1101_0101,
        .selected = 1,
        .fields = &.{
            .{ .name = "IGNITE", .lsb = 0, .width = 1, .decoded = "armed" },
            .{ .name = "FAN_MODE", .lsb = 1, .width = 2, .decoded = "convect" },
            .{ .name = "STEAM", .lsb = 3, .width = 1, .decoded = "off" },
            .{ .name = "DECK_MASK", .lsb = 4, .width = 4, .decoded = "top+mid" },
        },
    });
}
```

## Reference

From [`src/widget/bitfield_view.zig`](../../src/widget/bitfield_view.zig).

```zig
pub const BitfieldView = struct {
    register_name: []const u8 = "REG",
    value: u64 = 0,
    bit_width: u8 = 16,
    fields: []const BitField = &.{},
    show_binary: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No bitfields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    offset_style: Style = Style.default.withDim(),
    set_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    info_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *BitfieldView) ?usize;

    pub fn extract(self: BitfieldView, field: BitField) u64;

    pub fn handleKey(self: *BitfieldView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *BitfieldView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BitfieldView, area: Rect, buf: *Buffer) void;
};

pub const BitField = struct {
    name: []const u8,
    lsb: u6 = 0,
    width: u6 = 1,
    decoded: []const u8 = "",
};
```
