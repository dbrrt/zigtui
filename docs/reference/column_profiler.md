# ColumnProfiler

`ColumnProfiler`: result-set column summary table showing `null %`,
distinct cardinality, min..max range, and mini completeness bar.

![ColumnProfiler](../screenshots/column_profiler.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawColumnProfiler(s: *Stage) !void {
    try s.widget(zui.db.ColumnProfiler{
        .result_title = "Column Profile (10,000 rows)",
        .columns = &.{
            .{ .column_name = "ticket_total_eur", .sql_type = "numeric", .null_pct = 0, .distinct_label = "3.2k", .range_summary = "6..420" },
            .{ .column_name = "station_code", .sql_type = "varchar", .null_pct = 0, .distinct_label = "6", .range_summary = "GRL..PST" },
            .{ .column_name = "sommelier_note", .sql_type = "text", .null_pct = 68, .distinct_label = "410", .range_summary = "a..z" },
        },
    });
}
```

## Reference

From [`src/widget/column_profiler.zig`](../../src/widget/column_profiler.zig).

```zig
pub const ColumnProfiler = struct {
    result_title: []const u8 = "Column Profile (10,000 rows)",
    warn_null_pct: u8 = 20,
    columns: []const ColumnProfileRow = &.{},
    selected: usize = 0,
    drilldown_requested: ?usize = null,
    show_ranges: bool = true,
    show_distinct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No result columns to profile",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dense_success_style: Style = Style.default.withFg(.green),
    sparse_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sparseColumnCount(self: ColumnProfiler) usize;

    pub fn takeDrilldown(self: *ColumnProfiler) ?usize;

    pub fn handleKey(self: *ColumnProfiler, key: Key) bool;

    pub fn handleMouse(self: *ColumnProfiler, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ColumnProfiler, area: Rect, buf: *Buffer) void;
};

pub const ColumnProfileRow = struct {
    column_name: []const u8,
    sql_type: []const u8 = "numeric",
    null_pct: u8 = 0,
    distinct_label: []const u8 = "1.4k",
    range_summary: []const u8 = "4..180",
};
```
