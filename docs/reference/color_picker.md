# ColorPicker

`ColorPicker`: a color from a palette, by its red, green and blue, or by
its hex code, with a preview.

![ColorPicker](../screenshots/color_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawColorPicker(s: *Stage) !void {
    try s.widget(zui.ColorPicker{ .value = .{ .r = 245, .g = 158, .b = 11 }, .cursor = 10, .focused = true });
}
```

## Reference

From [`src/widget/color_picker.zig`](../../src/widget/color_picker.zig).

```zig
pub const ColorPicker = struct {
    value: Color.Rgb = .{ .r = 0, .g = 0, .b = 0 },
    /// Up to 32 colors, 8 to a row.
    palette: []const Color.Rgb = &default_palette,
    /// What the keys act on. Up and Down change it.
    part: Part = .palette,
    /// Color of the palette that the cursor is on.
    cursor: usize = 0,
    /// Digits typed into the hex code so far.
    digits: [6]u8 = undefined,
    n_digits: usize = 0,
    focused: bool = false,
    label_style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    unfilled_style: Style = Style.default.withDim(),

    pub const Part = enum { palette, red, green, blue, hex };

    pub const default_palette = [16]Color.Rgb{
        hex(0x000000), hex(0x7f1d1d), hex(0x78350f), hex(0x14532d), hex(0x164e63), hex(0x1e3a8a), hex(0x581c87), hex(0x525252),
        hex(0xffffff), hex(0xef4444), hex(0xf59e0b), hex(0x22c55e), hex(0x06b6d4), hex(0x3b82f6), hex(0xa855f7), hex(0xa3a3a3),
    };

    pub fn height(self: *const ColorPicker) u16;

    pub fn color(self: *const ColorPicker) Color;

    /// Up and Down go through the parts. In the palette, arrows move and
    /// Enter or Space takes the color. Left and Right change a channel,
    /// paging by 16. In the hex code, type six digits. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *ColorPicker, key: Key) bool;

    /// Reads `#rrggbb` or `rrggbb`. Returns whether it is one.
    pub fn setHex(self: *ColorPicker, code: []const u8) bool;

    /// A press on a color takes it, and one on a bar, or a drag along it,
    /// sets that channel. Returns whether the event was consumed.
    pub fn handleMouse(self: *ColorPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ColorPicker, area: Rect, buf: *Buffer) void;
};
```
