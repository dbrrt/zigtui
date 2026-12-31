# StructuralSearch

`StructuralSearch`: AST pattern query and rewrite pane matching metavariables
(`$EXPR`, `$ARGS`) across source files with per-site rewrite previews.

![StructuralSearch](../screenshots/structural_search.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStructuralSearch(s: *Stage) !void {
    try s.widget(zui.code.StructuralSearch{
        .title = "Structural Search",
        .pattern = "@clamp($X, $LO, $HI)",
        .rewrite = "std.math.clamp($X, $LO, $HI)",
        .selected = 1,
        .matches = &.{
            .{ .file = "sauce.zig", .line = 29, .matched = "@clamp(t, 50, 64)", .rewritten = "std.math.clamp(t, 50, 64)", .applied = true },
            .{ .file = "stock.zig", .line = 71, .matched = "@clamp(v, 10, 90)", .rewritten = "std.math.clamp(v, 10, 90)" },
            .{ .file = "menu.zig", .line = 44, .matched = "@clamp(n, 1, 12)", .rewritten = "std.math.clamp(n, 1, 12)" },
        },
    });
}
```

## Reference

From [`src/widget/structural_search.zig`](../../src/widget/structural_search.zig).

```zig
pub const StructuralSearch = struct {
    title: []const u8 = "Structural Search",
    pattern: []const u8 = "",
    rewrite: []const u8 = "",
    matches: []const AstMatch = &.{},
    selected: usize = 0,
    rewrite_requested: ?usize = null,
    show_rewrite: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No AST pattern matches",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pattern_info_style: Style = Style.default.withFg(.cyan).withBold(),
    metavar_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    rewrite_success_style: Style = Style.default.withFg(.green),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn appliedCount(self: StructuralSearch) usize;

    pub fn takeRewrite(self: *StructuralSearch) ?usize;

    pub fn handleKey(self: *StructuralSearch, key: Key) bool;

    pub fn handleMouse(self: *StructuralSearch, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StructuralSearch, area: Rect, buf: *Buffer) void;
};

pub const AstMatch = struct {
    file: []const u8,
    line: u32 = 1,
    matched: []const u8,
    rewritten: []const u8 = "",
    applied: bool = false,
};
```
