# SourceAsmSplit

`SourceAsmSplit`: interleaved and side-by-side source-to-instruction pane
highlighting corresponding machine instructions on cursor move.

![SourceAsmSplit](../screenshots/source_asm_split.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSourceAsmSplit(s: *Stage) !void {
    try s.widget(zui.dev.SourceAsmSplit{
        .function_name = "sauce.clampTemp",
        .pairs = &.{
            .{ .src_line = 40, .source_text = "const lo = @max(t, 58);", .pc_offset = "+00", .asm_text = "fmax s0, s0, s1" },
            .{ .src_line = 41, .source_text = "const hi = @min(lo, 65);", .pc_offset = "+04", .asm_text = "fmin s0, s0, s2", .is_pc = true },
            .{ .src_line = 42, .source_text = "sauce.temp = hi;", .pc_offset = "+08", .asm_text = "str  s0, [x0]" },
            .{ .src_line = 43, .source_text = "return hi;", .pc_offset = "+0c", .asm_text = "ret" },
        },
    });
}
```

## Reference

From [`src/widget/source_asm_split.zig`](../../src/widget/source_asm_split.zig).

```zig
pub const SourceAsmSplit = struct {
    function_name: []const u8 = "fn main",
    pairs: []const SourceAsmPair = &.{},
    selected: usize = 0,
    breakpoint_requested: ?usize = null,
    show_side_by_side: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No disassembly mapping",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pc_success_style: Style = Style.default.withFg(.green).withBold(),
    line_info_style: Style = Style.default.withFg(.cyan),
    asm_accent_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeBreakpoint(self: *SourceAsmSplit) ?usize;

    pub fn handleKey(self: *SourceAsmSplit, key: Key) bool;

    pub fn handleMouse(self: *SourceAsmSplit, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SourceAsmSplit, area: Rect, buf: *Buffer) void;
};

pub const SourceAsmPair = struct {
    src_line: u32,
    source_text: []const u8,
    pc_offset: []const u8,
    asm_text: []const u8,
    is_pc: bool = false,
};
```
