# StackLayoutView

`StackLayoutView`: active stack-frame byte diagram showing return address,
saved frame pointer, stack canary, locals, and red zone.

![StackLayoutView](../screenshots/stack_layout_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStackLayoutView(s: *Stage) !void {
    try s.widget(zui.dev.StackLayoutView{
        .frame_name = "whiskBatch(fp=0x7ffe2480)",
        .slots = &.{
            .{ .offset_bp = 8, .size_bytes = 8, .kind = .return_addr, .label = "ret -> serve+0x44", .value_hex = "0x1002b44" },
            .{ .offset_bp = 0, .size_bytes = 8, .kind = .saved_fp, .label = "saved rbp", .value_hex = "0x7ffe24c0" },
            .{ .offset_bp = -8, .size_bytes = 8, .kind = .canary, .label = "stack_canary", .value_hex = "0x9f2a81c0" },
            .{ .offset_bp = -24, .size_bytes = 16, .kind = .local, .label = "emulsion_buf", .value_hex = "62.5C" },
        },
    });
}
```

## Reference

From [`src/widget/stack_layout_view.zig`](../../src/widget/stack_layout_view.zig).

```zig
pub const StackLayoutView = struct {
    frame_name: []const u8 = "frame #0",
    slots: []const StackFrameSlot = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_values: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No stack frame slots",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ret_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    canary_success_style: Style = Style.default.withFg(.green).withBold(),
    redzone_danger_style: Style = Style.default.withFg(.red).withBold(),
    local_info_style: Style = Style.default.withFg(.cyan),
    fp_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: StackSlotKind) []const u8;

    pub fn totalFrameBytes(self: StackLayoutView) u32;

    pub fn takeInspect(self: *StackLayoutView) ?usize;

    pub fn handleKey(self: *StackLayoutView, key: Key) bool;

    pub fn handleMouse(self: *StackLayoutView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StackLayoutView, area: Rect, buf: *Buffer) void;
};

pub const StackSlotKind = enum {
    return_addr,
    saved_fp,
    canary,
    local,
    red_zone,
};

pub const StackFrameSlot = struct {
    offset_bp: i16,
    size_bytes: u16 = 8,
    kind: StackSlotKind = .local,
    label: []const u8,
    value_hex: []const u8 = "",
};
```
