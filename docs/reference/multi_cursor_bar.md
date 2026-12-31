# MultiCursorBar

`MultiCursorBar`: compact HUD counting active cursors, primary cursor index,
total selection byte span, alignment mode, and collapse-to-primary shortcut.

![MultiCursorBar](../screenshots/multi_cursor_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMultiCursorBar(s: *Stage) !void {
    try s.widget(zui.code.MultiCursorBar{
        .cursor_count = 6,
        .primary_index = 2,
        .selection_bytes = 144,
        .align_mode = .column,
    });
}
```

## Reference

From [`src/widget/multi_cursor_bar.zig`](../../src/widget/multi_cursor_bar.zig).

```zig
pub const MultiCursorBar = struct {
    cursor_count: u32 = 1,
    primary_index: u32 = 1,
    selection_bytes: u32 = 0,
    align_mode: CursorAlignMode = .none,
    collapse_shortcut: []const u8 = "Esc",
    collapse_requested: bool = false,
    show_hints: bool = true,
    focused: bool = true,
    style: Style = .{},
    badge_accent_style: Style = Style.default.withFg(.magenta).withBold().withReverse(),
    align_info_style: Style = Style.default.withFg(.cyan).withBold(),
    span_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = Style.default.withBold(),
    hint_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn alignLabel(m: CursorAlignMode) []const u8;

    pub fn takeCollapse(self: *MultiCursorBar) bool;

    pub fn handleKey(self: *MultiCursorBar, key: Key) bool;

    pub fn handleMouse(self: *MultiCursorBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MultiCursorBar, area: Rect, buf: *Buffer) void;
};

pub const CursorAlignMode = enum {
    none,
    column,
    token,
    delimiter,
};
```
