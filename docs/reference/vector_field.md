# VectorField

`VectorField`: 2D vector grid rendered with eight-way directional arrows,
magnitude color tiers, and a 2D cursor readout.

![VectorField](../screenshots/vector_field.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVectorField(s: *Stage) !void {
    try s.widget(zui.charts.VectorField{
        .title = "Hood Draft (m/s)",
        .cols = 6,
        .cursor_col = 3,
        .cursor_row = 1,
        .vectors = &.{
            .{ 0.8, 1.2 }, .{ 0.4, 1.8 }, .{ 0.1, 2.4 }, .{ -0.1, 2.5 }, .{ -0.4, 1.9 }, .{ -0.8, 1.2 },
            .{ 1.2, 0.9 }, .{ 0.7, 1.5 }, .{ 0.2, 2.1 }, .{ -0.2, 2.2 }, .{ -0.7, 1.6 }, .{ -1.1, 0.9 },
            .{ 1.0, 0.3 }, .{ 0.8, 0.8 }, .{ 0.3, 1.4 }, .{ -0.3, 1.4 }, .{ -0.8, 0.8 }, .{ -1.0, 0.3 },
            .{ 0.6, 0.0 }, .{ 0.5, 0.4 }, .{ 0.1, 0.8 }, .{ -0.1, 0.8 }, .{ -0.5, 0.4 }, .{ -0.6, 0.0 },
        },
    });
}
```

## Reference

From [`src/widget/vector_field.zig`](../../src/widget/vector_field.zig).

```zig
pub const VectorField = struct {
    title: []const u8 = "Vectors",
    /// Row-major `(dx, dy)` samples (`row * cols + col`); `+y` points up.
    vectors: []const [2]f64 = &.{},
    cols: usize = 0,
    cursor_col: usize = 0,
    cursor_row: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No vectors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    calm_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    strong_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn gridCols(self: VectorField) usize;

    pub fn gridRows(self: VectorField) usize;

    pub fn handleKey(self: *VectorField, key: Key) bool;

    pub fn handleMouse(self: *VectorField, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VectorField, area: Rect, buf: *Buffer) void;
};
```
