# ComparisonTable

`ComparisonTable`: side-by-side option matrix with sticky attribute labels,
highlighted recommendation marker, and row/column keyboard navigation.

![ComparisonTable](../screenshots/comparison_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawComparisonTable(s: *Stage) !void {
    try s.widget(zui.ComparisonTable{
        .selected = 0,
        .selected_col = 1,
        .options = &.{
            .{ .name = "Counter" },
            .{ .name = "Tasting", .recommended = true },
            .{ .name = "Private" },
        },
        .features = &.{
            .{ .label = "courses", .values = &.{ "3", "7", "9" } },
            .{ .label = "pairing", .values = &.{ "-", "yes", "yes" } },
            .{ .label = "patio", .values = &.{ "no", "yes", "yes" } },
            .{ .label = "lead time", .values = &.{ "walk-in", "24h", "72h" } },
        },
    });
}
```

## Reference

From [`src/widget/comparison_table.zig`](../../src/widget/comparison_table.zig).

```zig
pub const ComparisonTable = struct {
    options: []const ComparisonOption = &.{},
    features: []const ComparisonFeature = &.{},
    selected: usize = 0,
    selected_col: usize = 0,
    offset: usize = 0,
    picked_col: ?usize = null,
    show_recommended: bool = true,
    empty_text: []const u8 = "No options to compare",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    recommended_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    yes_success_style: Style = Style.default.withFg(.green).withBold(),
    no_meta_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Column index chosen with Enter, once.
    pub fn takePickedCol(self: *ComparisonTable) ?usize;

    /// Up/Down selects a feature row; Left/Right selects an option column; Enter picks it.
    pub fn handleKey(self: *ComparisonTable, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ComparisonTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ComparisonTable, area: Rect, buf: *Buffer) void;
};

pub const ComparisonOption = struct {
    name: []const u8,
    recommended: bool = false,
};

pub const ComparisonFeature = struct {
    label: []const u8,
    values: []const []const u8 = &.{},
};
```
