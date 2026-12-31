# SemanticTokensView

`SemanticTokensView`: cursor token inspector listing LSP token type,
modifier flags, TextMate scope, and resolved terminal `Style`.

![SemanticTokensView](../screenshots/semantic_tokens_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSemanticTokensView(s: *Stage) !void {
    try s.widget(zui.code.SemanticTokensView{
        .title = "Semantic Tokens",
        .selected = 0,
        .tokens = &.{
            .{ .lexeme = "whisk", .lsp_type = "fn", .modifiers = "pub", .tm_scope = "entity.name.fn", .resolved = "cyan+b" },
            .{ .lexeme = "temp_c", .lsp_type = "param", .modifiers = "ro", .tm_scope = "variable.param", .resolved = "fg" },
            .{ .lexeme = "Course", .lsp_type = "enum", .modifiers = "decl", .tm_scope = "entity.name.type", .resolved = "mag+b" },
            .{ .lexeme = "MAX_BRIX", .lsp_type = "const", .modifiers = "static", .tm_scope = "constant.numeric", .resolved = "yel" },
        },
    });
}
```

## Reference

From [`src/widget/semantic_tokens_view.zig`](../../src/widget/semantic_tokens_view.zig).

```zig
pub const SemanticTokensView = struct {
    title: []const u8 = "Semantic Tokens",
    tokens: []const SemanticTokenRow = &.{},
    selected: usize = 0,
    copy_requested: ?usize = null,
    show_scopes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No token under cursor",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lexeme_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan).withBold(),
    mod_warning_style: Style = Style.default.withFg(.yellow),
    scope_muted_style: Style = Style.default.withDim(),
    resolved_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeCopy(self: *SemanticTokensView) ?usize;

    pub fn handleKey(self: *SemanticTokensView, key: Key) bool;

    pub fn handleMouse(self: *SemanticTokensView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SemanticTokensView, area: Rect, buf: *Buffer) void;
};

pub const SemanticTokenRow = struct {
    lexeme: []const u8,
    lsp_type: []const u8,
    modifiers: []const u8 = "",
    tm_scope: []const u8 = "",
    resolved: []const u8 = "",
};
```
