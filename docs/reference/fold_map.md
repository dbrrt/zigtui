# FoldMap

`FoldMap`: hierarchical fold-region sidebar listing foldable code blocks,
line spans, collapsed state, and expand/collapse-level actions.

![FoldMap](../screenshots/fold_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFoldMap(s: *Stage) !void {
    try s.widget(zui.code.FoldMap{
        .title = "Fold Regions",
        .selected = 1,
        .regions = &.{
            .{ .label = "pub const Sauce = struct {", .start_line = 10, .end_line = 74, .depth = 0, .folded = false },
            .{ .label = "pub fn whiskEmulsion(...) {", .start_line = 18, .end_line = 42, .depth = 1, .folded = true },
            .{ .label = "while (temp_c > 58.0) {", .start_line = 26, .end_line = 37, .depth = 2, .folded = true },
            .{ .label = "test \"ribbon stage\" {", .start_line = 76, .end_line = 92, .depth = 0, .folded = false },
        },
    });
}
```

## Reference

From [`src/widget/fold_map.zig`](../../src/widget/fold_map.zig).

```zig
pub const FoldMap = struct {
    title: []const u8 = "Fold Regions",
    regions: []const FoldRegion = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    fold_level_requested: ?u8 = null,
    show_lines: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No foldable regions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    folded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    open_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn foldedCount(self: FoldMap) usize;

    pub fn takeToggle(self: *FoldMap) ?usize;

    pub fn takeFoldLevel(self: *FoldMap) ?u8;

    pub fn handleKey(self: *FoldMap, key: Key) bool;

    pub fn handleMouse(self: *FoldMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FoldMap, area: Rect, buf: *Buffer) void;
};

pub const FoldRegion = struct {
    label: []const u8,
    start_line: u32 = 1,
    end_line: u32 = 1,
    depth: u8 = 0,
    folded: bool = false,
};
```
