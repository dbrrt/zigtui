# CorrelationGrid

`CorrelationGrid`: lower-triangular asset correlation matrix (`-1.0..+1.0`)
colored and shaded from inverse (`-1.0`) through uncorrelated (`0`) to lockstep (`+1.0`).

![CorrelationGrid](../screenshots/correlation_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCorrelationGrid(s: *Stage) !void {
    try s.widget(zui.charts.CorrelationGrid{
        .title = "Ingredient Basket Corr",
        .assets = &.{ "WHT", "CRN", "SOY", "COF", "SUG" },
        .selected_row = 3,
        .selected_col = 1,
        .matrix = &.{
            &.{1.00},
            &.{ 0.81, 1.00 },
            &.{ 0.67, 0.74, 1.00 },
            &.{ -0.28, -0.35, -0.19, 1.00 },
            &.{ 0.14, 0.22, 0.31, 0.44, 1.00 },
        },
    });
}
```

## Reference

From [`src/widget/correlation_grid.zig`](../../src/widget/correlation_grid.zig).

```zig
pub const CorrelationGrid = struct {
    title: []const u8 = "Correlation",
    assets: []const []const u8 = &.{},
    /// Square or lower-triangular correlation rows (`[-1.0, +1.0]`).
    matrix: []const []const f64 = &.{},
    lower_triangle_only: bool = true,
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No matrix",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_pos_danger_style: Style = Style.default.withFg(.red).withBold(),
    mod_pos_warning_style: Style = Style.default.withFg(.yellow),
    neutral_muted_style: Style = Style.default.withDim(),
    neg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn dim(self: CorrelationGrid) usize;

    pub fn corrAt(self: CorrelationGrid, r: usize, c: usize) f64;

    pub fn handleKey(self: *CorrelationGrid, key: Key) bool;

    pub fn handleMouse(self: *CorrelationGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CorrelationGrid, area: Rect, buf: *Buffer) void;
};
```
