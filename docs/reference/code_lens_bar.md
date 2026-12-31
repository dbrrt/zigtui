# CodeLensBar

`CodeLensBar`: inline actionable annotations (`3 references`, `Run test`,
`Debug`, `2 implementations`) rendered above a source declaration.

![CodeLensBar](../screenshots/code_lens_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeLensBar(s: *Stage) !void {
    try s.widget(zui.code.CodeLensBar{
        .line_no = 42,
        .declaration = "pub fn whiskEmulsion(temp_c: f32) !Sauce {",
        .selected = 0,
        .items = &.{
            .{ .label = "Run test", .kind = .run_test },
            .{ .label = "Debug", .kind = .debug },
            .{ .label = "5 references", .kind = .references },
            .{ .label = "2 impls", .kind = .implementations },
        },
    });
}
```

## Reference

From [`src/widget/code_lens_bar.zig`](../../src/widget/code_lens_bar.zig).

```zig
pub const CodeLensBar = struct {
    declaration: []const u8 = "",
    line_no: u32 = 1,
    items: []const CodeLensItem = &.{},
    selected: usize = 0,
    activated: ?usize = null,
    show_declaration: bool = true,
    empty_text: []const u8 = "No code lenses",
    focused: bool = true,
    style: Style = .{},
    ref_info_style: Style = Style.default.withFg(.cyan),
    run_success_style: Style = Style.default.withFg(.green).withBold(),
    debug_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    impl_accent_style: Style = Style.default.withFg(.magenta),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindGlyph(k: CodeLensKind) []const u8;

    pub fn takeActivated(self: *CodeLensBar) ?usize;

    pub fn handleKey(self: *CodeLensBar, key: Key) bool;

    pub fn handleMouse(self: *CodeLensBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeLensBar, area: Rect, buf: *Buffer) void;
};

pub const CodeLensKind = enum {
    references,
    run_test,
    debug,
    implementations,
    action,
};

pub const CodeLensItem = struct {
    label: []const u8,
    kind: CodeLensKind = .references,
    enabled: bool = true,
};
```
