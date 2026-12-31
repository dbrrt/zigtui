# PromptDiff

`PromptDiff`: side-by-side prompt revision comparison highlighting `{{var}}`
template slots, added/removed/modified lines, and token count delta.

![PromptDiff](../screenshots/prompt_diff.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPromptDiff(s: *Stage) !void {
    try s.widget(zui.ai.PromptDiff{
        .title = "Sommelier Prompt",
        .before_label = "v3",
        .after_label = "v4",
        .before_tokens = 142,
        .after_tokens = 168,
        .selected = 1,
        .lines = &.{
            .{ .kind = .unchanged, .before = "Pair wine for {{dish}}.", .after = "Pair wine for {{dish}}." },
            .{ .kind = .modified, .before = "Pick 2 bottles.", .after = "Pick {{count}} under {{cap}}." },
            .{ .kind = .removed, .before = "Skip dessert wines.", .after = "" },
            .{ .kind = .added, .before = "", .after = "Flag {{allergens}} clearly." },
        },
    });
}
```

## Reference

From [`src/widget/prompt_diff.zig`](../../src/widget/prompt_diff.zig).

```zig
pub const PromptDiff = struct {
    title: []const u8 = "Prompt Diff",
    before_label: []const u8 = "v1",
    after_label: []const u8 = "v2",
    before_tokens: u32 = 0,
    after_tokens: u32 = 0,
    lines: []const PromptDiffLine = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No prompt revisions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    modified_warning_style: Style = Style.default.withFg(.yellow),
    var_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tokenDelta(self: PromptDiff) i64;

    pub fn countVariables(str: []const u8) usize;

    pub fn handleKey(self: *PromptDiff, key: Key) bool;

    pub fn handleMouse(self: *PromptDiff, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PromptDiff, area: Rect, buf: *Buffer) void;
};

pub const PromptDiffKind = enum {
    unchanged,
    added,
    removed,
    modified,
};

pub const PromptDiffLine = struct {
    kind: PromptDiffKind = .unchanged,
    before: []const u8 = "",
    after: []const u8 = "",
};
```
