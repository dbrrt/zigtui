# PromptLibrary

`PromptLibrary`: categorized saved-prompt browser showing version tags,
`{{variable}}` chips, token counts, preview line, and insert requests.

![PromptLibrary](../screenshots/prompt_library.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPromptLibrary(s: *Stage) !void {
    try s.widget(zui.ai.PromptLibrary{
        .title = "Kitchen Prompts",
        .selected = 0,
        .prompts = &.{
            .{ .category = "cellar", .name = "Wine Pairing", .version = "v4", .variables = &.{ "dish", "cap" }, .preview = "Suggest 2 wines for {{dish}} under {{cap}}.", .tokens = 168 },
            .{ .category = "prep", .name = "Mise Timeline", .version = "v2", .variables = &.{"covers"}, .preview = "Schedule station prep for {{covers}} dinner covers.", .tokens = 214 },
            .{ .category = "bakery", .name = "Hydration Calc", .version = "v3", .variables = &.{ "flour_g", "pct" }, .preview = "Compute baker's percentages for {{flour_g}}g at {{pct}}%.", .tokens = 142 },
        },
    });
}
```

## Reference

From [`src/widget/prompt_library.zig`](../../src/widget/prompt_library.zig).

```zig
pub const PromptLibrary = struct {
    title: []const u8 = "Prompt Library",
    prompts: []const SavedPrompt = &.{},
    selected: usize = 0,
    insert_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No saved prompts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    category_info_style: Style = Style.default.withFg(.magenta),
    version_success_style: Style = Style.default.withFg(.green),
    var_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInsertRequest(self: *PromptLibrary) ?usize;

    pub fn handleKey(self: *PromptLibrary, key: Key) bool;

    pub fn handleMouse(self: *PromptLibrary, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PromptLibrary, area: Rect, buf: *Buffer) void;
};

pub const SavedPrompt = struct {
    category: []const u8,
    name: []const u8,
    version: []const u8 = "v1",
    variables: []const []const u8 = &.{},
    preview: []const u8 = "",
    tokens: u32 = 0,
};
```
