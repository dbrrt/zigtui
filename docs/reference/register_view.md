# RegisterView

`RegisterView`: registers in as many columns as fit, with those that
changed marked.

![RegisterView](../screenshots/register_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRegisterView(s: *Stage) !void {
    try s.widget(zui.dev.RegisterView{
        .selected = 4,
        .registers = &.{
            .{ .name = "x0", .value = 0x16fdff2a8 },
            .{ .name = "x1", .value = 0x7, .changed = true },
            .{ .name = "x2" },
            .{ .name = "x3", .value = 0xffffffffffffffff },
            .{ .name = "x19", .value = 0x600000c04010, .changed = true },
            .{ .name = "x29", .value = 0x16fdff2f0 },
            .{ .name = "sp", .value = 0x16fdff290 },
            .{ .name = "pc", .value = 0x1000034c8, .changed = true },
            .{ .name = "cpsr", .value = 0x60001000, .bits = 32 },
        },
    });
}
```

## Reference

From [`src/widget/register_view.zig`](../../src/widget/register_view.zig).

```zig
pub const RegisterView = struct {
    registers: []const Register = &.{},
    selected: usize = 0,
    /// First row on screen.
    offset: usize = 0,
    base: enum { hex, decimal, signed } = .hex,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    zero_style: Style = Style.default.withDim(),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The arrow keys move, and `x`, `d` and `s` show the values in hex, as
    /// decimals or with a sign.
    pub fn handleKey(self: *RegisterView, key: Key, area: Rect) bool;

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *RegisterView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RegisterView, area: Rect, buf: *Buffer) void;
};

pub const Register = struct {
    name: []const u8,
    value: u64 = 0,
    bits: u8 = 64,
    changed: bool = false,
};
```
