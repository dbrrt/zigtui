# DisassemblyView

`DisassemblyView`: machine code with its jumps drawn as arrows at the
left.

![DisassemblyView](../screenshots/disassembly_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDisassemblyView(s: *Stage) !void {
    try s.widget(zui.dev.DisassemblyView{
        .counter = 0x34cc,
        .selected = 3,
        .instructions = &.{
            .{ .address = 0x34c4, .bytes = "\xf3\x03\x00\xaa", .mnemonic = "mov", .operands = "x19, x0" },
            .{ .address = 0x34c8, .bytes = "\x73\x00\x00\xb4", .mnemonic = "cbz", .operands = "x19, 0x34dc", .target = 0x34dc },
            .{ .address = 0x34cc, .bytes = "\x60\x02\x40\xf9", .mnemonic = "ldr", .operands = "x0, [x19]" },
            .{ .address = 0x34d0, .bytes = "\x9a\xff\xff\x97", .mnemonic = "bl", .operands = "carry" },
            .{ .address = 0x34d4, .bytes = "\x73\x06\x00\xf1", .mnemonic = "subs", .operands = "x19, x19, 1" },
            .{ .address = 0x34d8, .bytes = "\xa1\xff\xff\x54", .mnemonic = "b.ne", .operands = "0x34cc", .target = 0x34cc },
            .{ .address = 0x34dc, .bytes = "\xfd\x7b\xc1\xa8", .mnemonic = "ldp", .operands = "x29, x30, [sp], 16" },
            .{ .address = 0x34e0, .bytes = "\xc0\x03\x5f\xd6", .mnemonic = "ret" },
        },
    });
}
```

## Reference

From [`src/widget/disassembly_view.zig`](../../src/widget/disassembly_view.zig).

```zig
pub const DisassemblyView = struct {
    /// Ordered by their address.
    instructions: []const Instruction = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The address of the next one to run.
    counter: ?u64 = null,
    show_bytes: bool = true,
    focused: bool = true,
    style: Style = .{},
    address_style: Style = Style.default.withDim(),
    bytes_style: Style = Style.default.withDim(),
    mnemonic_style: Style = Style.default.withFg(.cyan),
    jump_style: Style = Style.default.withFg(.yellow),
    counter_style: Style = Style.default.withFg(.green).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Enter goes to the target of a jump. The arrow and paging keys move.
    pub fn handleKey(self: *DisassemblyView, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *DisassemblyView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DisassemblyView, area: Rect, buf: *Buffer) void;
};

pub const Instruction = struct {
    address: u64,
    /// The bytes, as they are in memory.
    bytes: []const u8 = "",
    mnemonic: []const u8,
    operands: []const u8 = "",
    /// Where it jumps to.
    target: ?u64 = null,
};
```
