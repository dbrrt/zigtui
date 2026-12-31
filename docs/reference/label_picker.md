# LabelPicker

`LabelPicker`: multi-select forge label popup with color tags,
descriptions, and inline create-label action.

![LabelPicker](../screenshots/label_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLabelPicker(s: *Stage) !void {
    try s.widget(zui.git.LabelPicker{
        .title = "PR Labels",
        .filter_query = "sauce",
        .labels = &.{
            .{ .name = "area:sauces", .color_tag = "#e06c75", .description = "Emulsions & reductions", .applied = true },
            .{ .name = "kind:perf", .color_tag = "#98c379", .description = "Prep latency & SIMD", .applied = true },
            .{ .name = "backport:v1", .color_tag = "#61afef", .description = "Cherry-pick to v1.x", .applied = false },
            .{ .name = "breaking", .color_tag = "#e5c07b", .description = "Recipe API change", .applied = false },
        },
    });
}
```

## Reference

From [`src/widget/label_picker.zig`](../../src/widget/label_picker.zig).

```zig
pub const LabelPicker = struct {
    title: []const u8 = "PR Labels",
    filter_query: []const u8 = "",
    labels: []const ForgeLabelOption = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    create_requested: bool = false,
    show_descriptions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No forge labels",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    desc_muted_style: Style = Style.default.withDim(),
    create_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn appliedCount(self: LabelPicker) usize;

    pub fn takeToggle(self: *LabelPicker) ?usize;

    pub fn takeCreate(self: *LabelPicker) bool;

    pub fn handleKey(self: *LabelPicker, key: Key) bool;

    pub fn handleMouse(self: *LabelPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LabelPicker, area: Rect, buf: *Buffer) void;
};

pub const ForgeLabelOption = struct {
    name: []const u8,
    color_tag: []const u8 = "",
    description: []const u8 = "",
    applied: bool = false,
};
```
