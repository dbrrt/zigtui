# DwarfBrowser

`DwarfBrowser`: DWARF debug-info DIE tree (`DW_TAG_subprogram`,
`DW_TAG_structure_type`) with byte size and source line mapping.

![DwarfBrowser](../screenshots/dwarf_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDwarfBrowser(s: *Stage) !void {
    try s.widget(zui.dev.DwarfBrowser{
        .unit_name = ".debug_info (sauce.zig)",
        .dies = &.{
            .{ .die_offset = 0x01e, .tag = "DW_TAG_structure", .name = "SauceBatch", .src_loc = "L14", .byte_size = 32, .depth = 0 },
            .{ .die_offset = 0x032, .tag = "DW_TAG_member", .name = "temp_c", .src_loc = "L15", .byte_size = 4, .depth = 1 },
            .{ .die_offset = 0x048, .tag = "DW_TAG_member", .name = "brix_q8", .src_loc = "L16", .byte_size = 2, .depth = 1 },
            .{ .die_offset = 0x064, .tag = "DW_TAG_subprog", .name = "whiskSimd", .src_loc = "L42", .byte_size = 96, .depth = 0 },
        },
    });
}
```

## Reference

From [`src/widget/dwarf_browser.zig`](../../src/widget/dwarf_browser.zig).

```zig
pub const DwarfBrowser = struct {
    unit_name: []const u8 = ".debug_info",
    dies: []const DwarfDieRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_locations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DWARF DIE entries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    name_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOpen(self: *DwarfBrowser) ?usize;

    pub fn handleKey(self: *DwarfBrowser, key: Key) bool;

    pub fn handleMouse(self: *DwarfBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DwarfBrowser, area: Rect, buf: *Buffer) void;
};

pub const DwarfDieRow = struct {
    die_offset: u32,
    tag: []const u8,
    name: []const u8,
    src_loc: []const u8 = "",
    byte_size: u16 = 0,
    depth: u8 = 0,
};
```
