# IndentGuides

`IndentGuides`: scope-indentation overlay previewing tab/space width,
mixed-indentation warnings, and active block guide column.

![IndentGuides](../screenshots/indent_guides.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIndentGuides(s: *Stage) !void {
    try s.widget(zui.code.IndentGuides{
        .title = "Indent Scope",
        .indent_width = 4,
        .active_depth = 1,
        .selected = 1,
        .lines = &.{
            .{ .line_no = 24, .depth = 0, .code = "pub fn reduceStock(vol_ml: u32) !u32 {" },
            .{ .line_no = 25, .depth = 1, .code = "if (vol_ml > 500) {" },
            .{ .line_no = 26, .depth = 2, .mixed = true, .code = "return vol_ml / 2;" },
            .{ .line_no = 27, .depth = 1, .code = "}" },
        },
    });
}
```

## Reference

From [`src/widget/indent_guides.zig`](../../src/widget/indent_guides.zig).

```zig
pub const IndentGuides = struct {
    title: []const u8 = "Indent Scope",
    indent_width: u8 = 4,
    kind: IndentKind = .spaces,
    active_depth: u8 = 1,
    lines: []const IndentLine = &.{},
    selected: usize = 0,
    show_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lines in scope",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    guide_muted_style: Style = Style.default.withDim(),
    mixed_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    gutter_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn mixedCount(self: IndentGuides) usize;

    pub fn kindLabel(k: IndentKind) []const u8;

    pub fn handleKey(self: *IndentGuides, key: Key) bool;

    pub fn handleMouse(self: *IndentGuides, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IndentGuides, area: Rect, buf: *Buffer) void;
};

pub const IndentKind = enum {
    spaces,
    tabs,
    mixed,
};

pub const IndentLine = struct {
    line_no: u32 = 1,
    depth: u8 = 0,
    mixed: bool = false,
    code: []const u8 = "",
};
```
