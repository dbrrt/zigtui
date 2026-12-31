# TraitMatrix

`TraitMatrix`: types-by-interfaces capability matrix marking implemented,
blanket-derived, partial, and missing protocol methods.

![TraitMatrix](../screenshots/trait_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTraitMatrix(s: *Stage) !void {
    try s.widget(zui.code.TraitMatrix{
        .title = "Trait Matrix",
        .selected_row = 1,
        .selected_col = 2,
        .traits = &.{ "Render", "Key", "Mouse", "Format" },
        .types = &.{
            .{ .type_name = "SauceCard", .cells = &.{ .implemented, .implemented, .blanket, .implemented } },
            .{ .type_name = "StockGauge", .cells = &.{ .implemented, .partial, .missing, .blanket } },
            .{ .type_name = "MenuTable", .cells = &.{ .implemented, .implemented, .implemented, .implemented } },
            .{ .type_name = "HerbBadge", .cells = &.{ .implemented, .missing, .missing, .blanket } },
        },
    });
}
```

## Reference

From [`src/widget/trait_matrix.zig`](../../src/widget/trait_matrix.zig).

```zig
pub const TraitMatrix = struct {
    title: []const u8 = "Trait Matrix",
    traits: []const []const u8 = &.{},
    types: []const TraitTypeRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    stub_requested: ?TraitCellPos = null,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No types or traits configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    impl_success_style: Style = Style.default.withFg(.green).withBold(),
    blanket_info_style: Style = Style.default.withFg(.cyan),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn missingCount(self: TraitMatrix) usize;

    pub fn takeStub(self: *TraitMatrix) ?TraitCellPos;

    pub fn stateGlyph(st: TraitCellState) []const u8;

    pub fn handleKey(self: *TraitMatrix, key: Key) bool;

    pub fn handleMouse(self: *TraitMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TraitMatrix, area: Rect, buf: *Buffer) void;
};

pub const TraitCellState = enum {
    implemented,
    blanket,
    partial,
    missing,
};

pub const TraitTypeRow = struct {
    type_name: []const u8,
    cells: []const TraitCellState = &.{},
};

pub const TraitCellPos = struct {
    row: usize,
    col: usize,
};
```
