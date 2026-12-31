# ExtractPreview

`ExtractPreview`: refactoring preview displaying extracted function name,
inferred parameters, return type, and call-site replacement diff lines.

![ExtractPreview](../screenshots/extract_preview.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawExtractPreview(s: *Stage) !void {
    try s.widget(zui.code.ExtractPreview{
        .title = "Extract Function",
        .fn_name = "temperYolks",
        .params = &.{ "yolks: u8", "butter_c: f32" },
        .return_type = "!Emulsion",
        .selected = 1,
        .diff_lines = &.{
            .{ .kind = .removed, .text = "const base = try whiskRaw(yolks, butter_c);" },
            .{ .kind = .added, .text = "const base = try temperYolks(yolks, butter_c);" },
            .{ .kind = .context, .text = "return season(base, .lemon);" },
            .{ .kind = .added, .text = "fn temperYolks(yolks: u8, butter_c: f32) !Emulsion" },
        },
    });
}
```

## Reference

From [`src/widget/extract_preview.zig`](../../src/widget/extract_preview.zig).

```zig
pub const ExtractPreview = struct {
    title: []const u8 = "Extract Function",
    fn_name: []const u8 = "",
    params: []const []const u8 = &.{},
    return_type: []const u8 = "void",
    diff_lines: []const ExtractDiffLine = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_signature: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Nothing selected to extract",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    param_accent_style: Style = Style.default.withFg(.magenta),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeApply(self: *ExtractPreview) bool;

    pub fn handleKey(self: *ExtractPreview, key: Key) bool;

    pub fn handleMouse(self: *ExtractPreview, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ExtractPreview, area: Rect, buf: *Buffer) void;
};

pub const ExtractLineKind = enum {
    context,
    removed,
    added,
};

pub const ExtractDiffLine = struct {
    kind: ExtractLineKind = .context,
    text: []const u8,
};
```
