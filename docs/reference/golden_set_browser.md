# GoldenSetBrowser

`GoldenSetBrowser`: curated benchmark test-case manager with tag filtering,
expected-tool assertions, and test-case edit requests.

![GoldenSetBrowser](../screenshots/golden_set_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGoldenSetBrowser(s: *Stage) !void {
    try s.widget(zui.ai.GoldenSetBrowser{
        .title = "Golden Benchmark Set",
        .selected = 0,
        .cases = &.{
            .{ .id = "G-01", .tag = "safety", .prompt = "Raw oyster advisory", .expected_tool = "check_allergen" },
            .{ .id = "G-02", .tag = "math", .prompt = "Scale 72% dough x18", .expected_tool = "scale_recipe" },
            .{ .id = "G-03", .tag = "safety", .prompt = "Sous-vide poultry 60C", .expected_tool = "usda_hold_time" },
            .{ .id = "G-04", .tag = "wine", .prompt = "Pair Chablis w/ sole", .expected_tool = "cellar_lookup" },
        },
    });
}
```

## Reference

From [`src/widget/golden_set_browser.zig`](../../src/widget/golden_set_browser.zig).

```zig
pub const GoldenSetBrowser = struct {
    title: []const u8 = "Golden Benchmark Set",
    filter_tag: []const u8 = "",
    cases: []const GoldenCase = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_tools: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No golden benchmark cases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    tool_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn matchingCount(self: GoldenSetBrowser) usize;

    pub fn takeEdit(self: *GoldenSetBrowser) ?usize;

    pub fn handleKey(self: *GoldenSetBrowser, key: Key) bool;

    pub fn handleMouse(self: *GoldenSetBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GoldenSetBrowser, area: Rect, buf: *Buffer) void;
};

pub const GoldenCase = struct {
    id: []const u8,
    tag: []const u8 = "core",
    prompt: []const u8,
    expected_tool: []const u8 = "",
};
```
