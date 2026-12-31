# RelocationTable

`RelocationTable`: object-file relocations list (`R_X86_64_PLT32`,
`R_AARCH64_CALL26`) linking section offset, target symbol, and addend.

![RelocationTable](../screenshots/relocation_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRelocationTable(s: *Stage) !void {
    try s.widget(zui.dev.RelocationTable{
        .section_title = "sauce.o (.rela.text)",
        .entries = &.{
            .{ .offset = 0x001c, .reloc_type = "R_X86_64_PLT32", .symbol = "whiskBatch", .addend = -4 },
            .{ .offset = 0x0038, .reloc_type = "R_X86_64_PC32", .symbol = ".rodata.brix", .addend = 16 },
            .{ .offset = 0x0054, .reloc_type = "R_X86_64_GOTPCREL", .symbol = "oven_clock", .addend = -4 },
            .{ .offset = 0x0070, .reloc_type = "R_X86_64_PLT32", .symbol = "clampTemp", .addend = -4 },
        },
    });
}
```

## Reference

From [`src/widget/relocation_table.zig`](../../src/widget/relocation_table.zig).

```zig
pub const RelocationTable = struct {
    section_title: []const u8 = ".rela.text",
    entries: []const RelocationEntry = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_addends: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No relocations in section",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    type_accent_style: Style = Style.default.withFg(.magenta),
    sym_success_style: Style = Style.default.withFg(.green).withBold(),
    off_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeJump(self: *RelocationTable) ?usize;

    pub fn handleKey(self: *RelocationTable, key: Key) bool;

    pub fn handleMouse(self: *RelocationTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RelocationTable, area: Rect, buf: *Buffer) void;
};

pub const RelocationEntry = struct {
    offset: u64,
    reloc_type: []const u8,
    symbol: []const u8,
    addend: i32 = 0,
};
```
