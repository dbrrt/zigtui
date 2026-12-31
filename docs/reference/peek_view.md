# PeekView

`PeekView`: inline VS Code-style peek definition and peek references split
box showing a numbered code preview alongside selectable target locations.

![PeekView](../screenshots/peek_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPeekView(s: *Stage) !void {
    const snip_a = [_][]const u8{
        "pub fn render(self: CodeEditor, area: Rect) void {",
        "    self.area.render(area, buf);",
        "    self.highlightBracket(area, buf);",
        "}",
    };
    const snip_b = [_][]const u8{
        "editor.render(editor_rect, buf);",
    };
    try s.widget(zui.code.PeekView{
        .title = "Peek References",
        .selected = 0,
        .locations = &.{
            .{ .file = "src/code_editor.zig", .line = 142, .symbol = "render", .start_line = 141, .snippet = &snip_a },
            .{ .file = "src/workbench.zig", .line = 88, .symbol = "view", .start_line = 88, .snippet = &snip_b },
            .{ .file = "src/main.zig", .line = 24, .symbol = "main", .start_line = 24, .snippet = &snip_b },
        },
    });
}
```

## Reference

From [`src/widget/peek_view.zig`](../../src/widget/peek_view.zig).

```zig
pub const PeekView = struct {
    title: []const u8 = "Peek References",
    locations: []const PeekLocation = &.{},
    selected: usize = 0,
    offset: usize = 0,
    is_open: bool = true,
    jumped: ?usize = null,
    show_line_numbers: bool = true,
    list_width: u16 = 22,
    borders: block.BorderSet = .plain,
    empty_text: []const u8 = "No references found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withFg(.blue),
    gutter_style: Style = Style.default.withDim(),
    code_style: Style = .{},
    highlight_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),
    path_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the index of the location jumped to, once.
    pub fn takeJump(self: *PeekView) ?usize;

    pub fn handleKey(self: *PeekView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *PeekView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PeekView, area: Rect, buf: *Buffer) void;
};

pub const PeekLocation = struct {
    file: []const u8,
    line: u32 = 1,
    col: u32 = 1,
    symbol: []const u8 = "",
    /// First 1-based line number of `snippet`.
    start_line: u32 = 1,
    /// Lines of source code surrounding `line`.
    snippet: []const []const u8 = &.{},
};
```
