# ModeLine

`ModeLine`: modal editor status strip displaying mode badge (`NORMAL`,
`INSERT`, `VISUAL`, `COMMAND`), pending operator, register, macro recording
indicator, modified marker, and cursor coordinates.

![ModeLine](../screenshots/mode_line.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawModeLine(s: *Stage) !void {
    try s.widget(zui.code.ModeLine{
        .mode = .normal,
        .file_path = "src/emulsion.zig",
        .modified = true,
        .pending_op = "d",
        .active_register = "a",
        .recording_macro = "q",
        .cursor_line = 84,
        .cursor_col = 19,
    });
}
```

## Reference

From [`src/widget/mode_line.zig`](../../src/widget/mode_line.zig).

```zig
pub const ModeLine = struct {
    mode: EditorMode = .normal,
    file_path: []const u8 = "src/sauce.zig",
    modified: bool = false,
    pending_op: []const u8 = "",
    active_register: []const u8 = "\"",
    recording_macro: []const u8 = "",
    cursor_line: u32 = 1,
    cursor_col: u32 = 1,
    show_position: bool = true,
    focused: bool = true,
    style: Style = .{},
    normal_info_style: Style = Style.default.withFg(.cyan).withBold().withReverse(),
    insert_success_style: Style = Style.default.withFg(.green).withBold().withReverse(),
    visual_accent_style: Style = Style.default.withFg(.magenta).withBold().withReverse(),
    command_warning_style: Style = Style.default.withFg(.yellow).withBold().withReverse(),
    macro_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeName(m: EditorMode) []const u8;

    pub fn handleKey(self: *ModeLine, key: Key) bool;

    pub fn handleMouse(self: *ModeLine, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ModeLine, area: Rect, buf: *Buffer) void;
};

pub const EditorMode = enum {
    normal,
    insert,
    visual,
    visual_line,
    visual_block,
    command,
    replace,
};
```
