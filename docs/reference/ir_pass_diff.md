# IrPassDiff

`IrPassDiff`: compiler optimization pipeline viewer diffing IR before and
after each selected lowering or optimization pass.

![IrPassDiff](../screenshots/ir_pass_diff.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIrPassDiff(s: *Stage) !void {
    try s.widget(zui.dev.IrPassDiff{
        .function_name = "@whiskKernel",
        .passes = &.{
            .{
                .name = "SROA",
                .delta_insts = -2,
                .lines = &.{
                    .{ .op = .unchanged, .inst = "%t = load f32, ptr %arg0" },
                    .{ .op = .removed, .inst = "%slot = alloca f32, align 4" },
                    .{ .op = .added, .inst = "%doubled = fadd f32 %t, %t" },
                    .{ .op = .added, .inst = "ret f32 %doubled" },
                },
            },
            .{
                .name = "InstCombine",
                .delta_insts = -1,
                .lines = &.{
                    .{ .op = .unchanged, .inst = "%t = load f32, ptr %arg0" },
                    .{ .op = .removed, .inst = "%m = fmul f32 %t, 1.0" },
                    .{ .op = .added, .inst = "ret f32 %t" },
                },
            },
            .{
                .name = "SLPVectorize",
                .delta_insts = -3,
                .lines = &.{
                    .{ .op = .added, .inst = "%v = fadd <4 x f32> %a, %b" },
                },
            },
        },
    });
}
```

## Reference

From [`src/widget/ir_pass_diff.zig`](../../src/widget/ir_pass_diff.zig).

```zig
pub const IrPassDiff = struct {
    function_name: []const u8 = "@kernel",
    passes: []const IrOptPass = &.{},
    selected_pass: usize = 0,
    selected_line: usize = 0,
    inspect_requested: ?usize = null,
    show_unchanged: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IR optimization passes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    removed_danger_style: Style = Style.default.withFg(.red),
    pass_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    inst_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInspect(self: *IrPassDiff) ?usize;

    pub fn visibleLineCount(self: IrPassDiff, pass_idx: usize) usize;

    pub fn handleKey(self: *IrPassDiff, key: Key) bool;

    pub fn handleMouse(self: *IrPassDiff, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IrPassDiff, area: Rect, buf: *Buffer) void;
};

pub const IrDiffOp = enum {
    unchanged,
    removed,
    added,
};

pub const IrDiffLine = struct {
    op: IrDiffOp = .unchanged,
    inst: []const u8,
};

pub const IrOptPass = struct {
    name: []const u8,
    delta_insts: i16 = 0,
    lines: []const IrDiffLine = &.{},
};
```
