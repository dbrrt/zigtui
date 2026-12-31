# DataQualityCard

`DataQualityCard`: table assertions scorecard (`not_null`, `unique`,
`freshness`, `row_count_drift`) with failing-row count and sample query hint.

![DataQualityCard](../screenshots/data_quality_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDataQualityCard(s: *Stage) !void {
    try s.widget(zui.db.DataQualityCard{
        .dataset_title = "DQ Scorecard: mart.daily_revenue",
        .assertions = &.{
            .{ .rule_name = "not_null_pk", .target_column = "order_id", .bad_rows = 0, .outcome = .passed },
            .{ .rule_name = "row_count_drift", .target_column = "service_dt", .bad_rows = 3, .outcome = .warned },
            .{ .rule_name = "positive_total", .target_column = "gross_eur", .bad_rows = 14, .outcome = .failed },
        },
    });
}
```

## Reference

From [`src/widget/data_quality_card.zig`](../../src/widget/data_quality_card.zig).

```zig
pub const DataQualityCard = struct {
    dataset_title: []const u8 = "DQ Scorecard: mart.daily_revenue",
    assertions: []const DqAssertionRow = &.{},
    selected: usize = 0,
    query_requested: ?usize = null,
    show_columns: bool = true,
    show_bad_rows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No data-quality assertions configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    col_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failedCount(self: DataQualityCard) usize;

    pub fn passScorePct(self: DataQualityCard) u8;

    pub fn takeQuery(self: *DataQualityCard) ?usize;

    pub fn handleKey(self: *DataQualityCard, key: Key) bool;

    pub fn handleMouse(self: *DataQualityCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DataQualityCard, area: Rect, buf: *Buffer) void;
};

pub const DqAssertionOutcome = enum {
    passed,
    warned,
    failed,
};

pub const DqAssertionRow = struct {
    rule_name: []const u8,
    target_column: []const u8 = "id",
    bad_rows: u32 = 0,
    outcome: DqAssertionOutcome = .passed,
};
```
