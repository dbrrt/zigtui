# ChordMatrix

`ChordMatrix`: directed category-to-category flow matrix with heat-shaded
cells, outbound row bars, inbound column totals, and 2D cursor readout.

![ChordMatrix](../screenshots/chord_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChordMatrix(s: *Stage) !void {
    try s.widget(zui.charts.ChordMatrix{
        .labels = &.{ "Prep", "Broth", "Grill", "Pass" },
        .selected_row = 1,
        .selected_col = 3,
        .flows = &.{
            0, 28, 16, 4,
            0, 0,  6,  38,
            0, 4,  0,  22,
            2, 0,  0,  0,
        },
    });
}
```

## Reference

From [`src/widget/chord_matrix.zig`](../../src/widget/chord_matrix.zig).

```zig
pub const ChordMatrix = struct {
    labels: []const []const u8 = &.{},
    /// Row-major `labels.len * labels.len` directed flows (`from * n + to`).
    flows: []const f64 = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_totals: bool = true,
    empty_text: []const u8 = "No flows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_accent_style: Style = Style.default.withFg(.cyan),
    mid_success_style: Style = Style.default.withFg(.green),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ChordMatrix, key: Key) bool;

    pub fn handleMouse(self: *ChordMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ChordMatrix, area: Rect, buf: *Buffer) void;
};
```
