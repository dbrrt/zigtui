# SuggestionCard

`SuggestionCard`: inline proposed-edit review comment rendering applyable
line diff, author note, and batch-commit checkbox.

![SuggestionCard](../screenshots/suggestion_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSuggestionCard(s: *Stage) !void {
    try s.widget(zui.git.SuggestionCard{
        .author = "auguste",
        .file_line = "sauce.zig:48",
        .note = "Keep hollandaise below egg coagulation point\"",
        .batched = true,
        .old_lines = &.{"const max_temp_c: f32 = 72.0;"},
        .new_lines = &.{
            "const max_temp_c: f32 = 65.5;",
            "const hold_mins: u16 = 45;",
        },
    });
}
```

## Reference

From [`src/widget/suggestion_card.zig`](../../src/widget/suggestion_card.zig).

```zig
pub const SuggestionCard = struct {
    author: []const u8 = "reviewer",
    file_line: []const u8 = "file.zig:1",
    note: []const u8 = "",
    old_lines: []const []const u8 = &.{},
    new_lines: []const []const u8 = &.{},
    batched: bool = false,
    applied: bool = false,
    action_requested: ?SuggestionAction = null,
    show_note: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty review suggestion",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red),
    batch_info_style: Style = Style.default.withFg(.cyan).withBold(),
    note_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeAction(self: *SuggestionCard) ?SuggestionAction;

    pub fn handleKey(self: *SuggestionCard, key: Key) bool;

    pub fn handleMouse(self: *SuggestionCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SuggestionCard, area: Rect, buf: *Buffer) void;
};

pub const SuggestionAction = enum {
    apply_now,
    toggle_batch,
};
```
