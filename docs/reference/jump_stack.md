# JumpStack

`JumpStack`: backward and forward cursor-jump history list marking the
current active stack frame, relative step delta, file coordinate, and snippet.

![JumpStack](../screenshots/jump_stack.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJumpStack(s: *Stage) !void {
    try s.widget(zui.code.JumpStack{
        .title = "Jump Stack",
        .current = 2,
        .selected = 2,
        .entries = &.{
            .{ .file = "stock.zig", .line = 14, .col = 5, .snippet = "pub fn mirepoixRatio() Vec3 {" },
            .{ .file = "sauce.zig", .line = 62, .col = 9, .snippet = "const base = try reduce(stock, 0.5);" },
            .{ .file = "emulsion.zig", .line = 88, .col = 17, .snippet = "return whisk(base, butter_c);" },
            .{ .file = "plate.zig", .line = 31, .col = 3, .snippet = "try garnish(.chives);" },
        },
    });
}
```

## Reference

From [`src/widget/jump_stack.zig`](../../src/widget/jump_stack.zig).

```zig
pub const JumpStack = struct {
    title: []const u8 = "Jump List",
    entries: []const JumpEntry = &.{},
    current: usize = 0,
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_delta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Jump stack empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    current_success_style: Style = Style.default.withFg(.green).withBold(),
    back_info_style: Style = Style.default.withFg(.cyan),
    fwd_warning_style: Style = Style.default.withFg(.yellow),
    path_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeJump(self: *JumpStack) ?usize;

    pub fn handleKey(self: *JumpStack, key: Key) bool;

    pub fn handleMouse(self: *JumpStack, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JumpStack, area: Rect, buf: *Buffer) void;
};

pub const JumpEntry = struct {
    file: []const u8,
    line: u32 = 1,
    col: u32 = 1,
    snippet: []const u8 = "",
};
```
