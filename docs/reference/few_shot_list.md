# FewShotList

`FewShotList`: curated input/output prompt examples with enable toggles,
token counts, active-token rollup, and inline pair preview.

![FewShotList](../screenshots/few_shot_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFewShotList(s: *Stage) !void {
    try s.widget(zui.ai.FewShotList{
        .selected = 0,
        .examples = &.{
            .{ .label = "allergy-note", .input = "no sesame on table 4", .output = "{\"omit\":[\"sesame_oil\",\"goma\"]}", .tokens = 42, .enabled = true },
            .{ .label = "split-course", .input = "fire gyoza first, hold ramen", .output = "{\"course_1\":[\"gyoza\"],\"hold\":[\"ramen\"]}", .tokens = 58, .enabled = true },
            .{ .label = "comp-tea", .input = "birthday green tea on house", .output = "{\"comp\":[\"sencha\"],\"reason\":\"bday\"}", .tokens = 46, .enabled = false },
            .{ .label = "rush-mod", .input = "extra chashu + soft egg", .output = "{\"add\":[\"chashu\",\"ajitama\"]}", .tokens = 39, .enabled = true },
        },
    });
}
```

## Reference

From [`src/widget/few_shot_list.zig`](../../src/widget/few_shot_list.zig).

```zig
pub const FewShotList = struct {
    examples: []const FewShotExample = &.{},
    show_header: bool = true,
    show_preview: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    toggled: ?usize = null,
    empty_text: []const u8 = "No few-shot examples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green),
    input_accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Example index toggled with Space/Enter or double-click, once.
    pub fn takeToggled(self: *FewShotList) ?usize;

    pub fn handleKey(self: *FewShotList, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *FewShotList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FewShotList, area: Rect, buf: *Buffer) void;
};

pub const FewShotExample = struct {
    label: []const u8 = "",
    input: []const u8,
    output: []const u8,
    tokens: u32 = 0,
    enabled: bool = true,
};
```
