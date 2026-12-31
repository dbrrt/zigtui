# RegisterList

`RegisterList`: yank and macro register table previewing register slot key,
content kind (`char`/`line`/`block`/`macro`), byte size, and first-line snippet.

![RegisterList](../screenshots/register_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRegisterList(s: *Stage) !void {
    try s.widget(zui.code.RegisterList{
        .title = "Editor Registers",
        .selected = 0,
        .entries = &.{
            .{ .slot = "\"\"", .kind = .linewise, .byte_len = 48, .preview = "pub fn whiskEmulsion(temp_c: f32) !Sauce {" },
            .{ .slot = "\"a", .kind = .charwise, .byte_len = 19, .preview = "clarified_butter_ml" },
            .{ .slot = "\"+", .kind = .blockwise, .byte_len = 64, .preview = "const ratio: f32 = 0.72;" },
            .{ .slot = "@q", .kind = .macro, .byte_len = 14, .preview = "^f:lciw0.75^[j" },
        },
    });
}
```

## Reference

From [`src/widget/register_list.zig`](../../src/widget/register_list.zig).

```zig
pub const RegisterList = struct {
    title: []const u8 = "Editor Registers",
    entries: []const RegisterEntry = &.{},
    selected: usize = 0,
    paste_requested: ?usize = null,
    show_bytes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No populated registers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    reg_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    macro_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn macroCount(self: RegisterList) usize;

    pub fn takePaste(self: *RegisterList) ?usize;

    pub fn kindBadge(k: RegisterKind) []const u8;

    pub fn handleKey(self: *RegisterList, key: Key) bool;

    pub fn handleMouse(self: *RegisterList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RegisterList, area: Rect, buf: *Buffer) void;
};

pub const RegisterKind = enum {
    charwise,
    linewise,
    blockwise,
    macro,
};

pub const RegisterEntry = struct {
    slot: []const u8,
    kind: RegisterKind = .charwise,
    byte_len: u32 = 0,
    preview: []const u8 = "",
};
```
