# SpellcheckList

`SpellcheckList`: identifier-aware prose and comment typo list splitting
camelCase/snake_case subwords with replace, dictionary, and ignore actions.

![SpellcheckList](../screenshots/spellcheck_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSpellcheckList(s: *Stage) !void {
    try s.widget(zui.code.SpellcheckList{
        .title = "Identifier Spellcheck",
        .selected = 0,
        .typos = &.{
            .{ .token = "calcHolandaise", .subword = "Holandaise", .suggestion = "Hollandaise", .file = "sauce.zig", .line = 19 },
            .{ .token = "mirepiox_g", .subword = "mirepiox", .suggestion = "mirepoix", .file = "stock.zig", .line = 44 },
            .{ .token = "bechamelViscocity", .subword = "Viscocity", .suggestion = "Viscosity", .file = "roux.zig", .line = 62 },
            .{ .token = "caramlize_ms", .subword = "caramlize", .suggestion = "caramelize", .file = "glaze.zig", .line = 11 },
        },
    });
}
```

## Reference

From [`src/widget/spellcheck_list.zig`](../../src/widget/spellcheck_list.zig).

```zig
pub const SpellcheckList = struct {
    title: []const u8 = "Identifier Spellcheck",
    typos: []const SpellTypo = &.{},
    selected: usize = 0,
    decision_requested: ?SpellDecision = null,
    show_subword: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No spelling issues detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    typo_danger_style: Style = Style.default.withFg(.red).withBold(),
    subword_warning_style: Style = Style.default.withFg(.yellow),
    suggest_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeDecision(self: *SpellcheckList) ?SpellDecision;

    pub fn handleKey(self: *SpellcheckList, key: Key) bool;

    pub fn handleMouse(self: *SpellcheckList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SpellcheckList, area: Rect, buf: *Buffer) void;
};

pub const SpellAction = enum {
    replace,
    add_dict,
    ignore,
};

pub const SpellTypo = struct {
    token: []const u8,
    subword: []const u8 = "",
    suggestion: []const u8 = "",
    file: []const u8 = "",
    line: u32 = 1,
};

pub const SpellDecision = struct {
    index: usize,
    action: SpellAction,
};
```
