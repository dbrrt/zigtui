# MarkList

`MarkList`: local, global, and numbered file marks table (`a-z`, `A-Z`, `0-9`)
displaying file coordinate, line preview, and jump or delete actions.

![MarkList](../screenshots/mark_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMarkList(s: *Stage) !void {
    try s.widget(zui.code.MarkList{
        .title = "File Marks",
        .selected = 0,
        .marks = &.{
            .{ .slot = "a", .scope = .local, .file = "emulsion.zig", .line = 42, .col = 5, .preview = "const ratio: f32 = 0.72;" },
            .{ .slot = "M", .scope = .global, .file = "menu.zig", .line = 18, .col = 1, .preview = "pub const Course = enum {" },
            .{ .slot = "S", .scope = .global, .file = "stock.zig", .line = 94, .col = 9, .preview = "try clarify(.veal, 180);" },
            .{ .slot = "0", .scope = .numbered, .file = "plate.zig", .line = 31, .col = 3, .preview = "try garnish(.chives);" },
        },
    });
}
```

## Reference

From [`src/widget/mark_list.zig`](../../src/widget/mark_list.zig).

```zig
pub const MarkList = struct {
    title: []const u8 = "File Marks",
    marks: []const MarkEntry = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    delete_requested: ?usize = null,
    show_location: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No file marks set",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    local_info_style: Style = Style.default.withFg(.cyan).withBold(),
    global_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    num_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn globalCount(self: MarkList) usize;

    pub fn takeJump(self: *MarkList) ?usize;

    pub fn takeDelete(self: *MarkList) ?usize;

    pub fn scopeBadge(sc: MarkScope) []const u8;

    pub fn handleKey(self: *MarkList, key: Key) bool;

    pub fn handleMouse(self: *MarkList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MarkList, area: Rect, buf: *Buffer) void;
};

pub const MarkScope = enum {
    local,
    global,
    numbered,
};

pub const MarkEntry = struct {
    slot: []const u8,
    scope: MarkScope = .local,
    file: []const u8 = "",
    line: u32 = 1,
    col: u32 = 1,
    preview: []const u8 = "",
};
```
