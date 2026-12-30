# SnippetPicker

`SnippetPicker`: code template picker with trigger prefix, description,
and a live preview pane highlighting `$1` tab-stop placeholders.

![SnippetPicker](../screenshots/snippet_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSnippetPicker(s: *Stage) !void {
    try s.widget(zui.code.SnippetPicker{
        .selected = 0,
        .snippets = &.{
            .{
                .prefix = "testw",
                .description = "widget expectRender test",
                .body = "test \"${1:widget}\" {\n    try expectRender(alloc, $2, $3, w, \"$0\");\n}",
            },
            .{
                .prefix = "rowit",
                .description = "visible row loop",
                .body = "var it = rows.visible(self, ${1:total}, area);\nwhile (it.next()) |row| { $0 }",
            },
            .{
                .prefix = "hkey",
                .description = "handleKey skeleton",
                .body = "pub fn handleKey(self: *${1:Self}, key: Key) bool {\n    $0\n}",
            },
        },
    });
}
```

## Reference

From [`src/widget/snippet_picker.zig`](../../src/widget/snippet_picker.zig).

```zig
pub const SnippetPicker = struct {
    snippets: []const CodeSnippet = &.{},
    show_preview: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No snippets",
    focused: bool = true,
    style: Style = .{},
    prefix_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    tabstop_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    code_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Snippet index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SnippetPicker) ?usize;

    pub fn handleKey(self: *SnippetPicker, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SnippetPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SnippetPicker, area: Rect, buf: *Buffer) void;
};

pub const CodeSnippet = struct {
    prefix: []const u8,
    description: []const u8 = "",
    body: []const u8,
};
```
