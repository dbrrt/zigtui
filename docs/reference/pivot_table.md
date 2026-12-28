# PivotTable

`PivotTable`: numbers by row and by column, with their totals.

![PivotTable](../screenshots/pivot_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPivotTable(s: *Stage) !void {
    try s.widget(zui.PivotTable{
        .corner = "Dish",
        .rows = &.{ "Ramen", "Pasta", "Tacos" },
        .columns = &.{ "Mon", "Tue", "Wed" },
        .values = &.{ &.{ 14, 12, 19 }, &.{ 8, null, 11 }, &.{ 5, 9, 7 } },
        .label_width = 8,
        .column_width = 6,
        .selected_row = 1,
        .selected_column = 2,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/pivot_table.zig`](../../src/widget/pivot_table.zig).

```zig
pub const PivotTable = struct {
    /// Written in the corner, such as "dish / day".
    corner: []const u8 = "",
    rows: []const []const u8,
    columns: []const []const u8,
    /// One slice per row with one value per column. Null, or a missing one,
    /// is blank.
    values: []const []const ?f64,
    decimals: u8 = 0,
    /// Add a last row and a last column with the sums.
    totals: bool = true,
    selected_row: usize = 0,
    selected_column: usize = 0,
    offset: usize = 0,
    /// First column shown after the headings.
    column_offset: usize = 0,
    focused: bool = false,
    label_width: u16 = 12,
    column_width: u16 = 8,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    total_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Columns past this many are not shown.
    pub const max_columns = 100;

    /// A value, or a sum in the last row or column.
    pub fn valueAt(self: *const PivotTable, row: usize, column: usize) ?f64;

    /// Arrows, paging, Home and End move between the values. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *PivotTable, key: Key, area: Rect) bool;

    /// A left press selects a value and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *PivotTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PivotTable, area: Rect, buf: *Buffer) void;
};
```
