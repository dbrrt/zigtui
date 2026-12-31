# ResultDiffView

`ResultDiffView`: query-result comparison grid keying rows by primary key
to highlight value deltas between two runs or environments.

![ResultDiffView](../screenshots/result_diff_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawResultDiffView(s: *Stage) !void {
    try s.widget(zui.db.ResultDiffView{
        .title = "Result Diff (staging vs prod)",
        .rows_diff = &.{
            .{ .pk_key = "dish_id=104", .column_name = "price_eur", .left_value = "28.00", .right_value = "31.50", .diff_kind = .modified },
            .{ .pk_key = "dish_id=108", .column_name = "price_eur", .left_value = "19.00", .right_value = "19.00", .diff_kind = .unchanged },
            .{ .pk_key = "dish_id=112", .column_name = "slug", .right_value = "tarte_tatin", .diff_kind = .inserted },
            .{ .pk_key = "dish_id=091", .column_name = "slug", .left_value = "winter_consomme", .diff_kind = .deleted },
        },
    });
}
```

## Reference

From [`src/widget/result_diff_view.zig`](../../src/widget/result_diff_view.zig).

```zig
pub const ResultDiffView = struct {
    title: []const u8 = "Result Diff (staging vs prod)",
    rows_diff: []const ResultDiffRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_unchanged: bool = true,
    show_column: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No query result deltas",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deleted_danger_style: Style = Style.default.withFg(.red).withBold(),
    pk_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn deltaCount(self: ResultDiffView) usize;

    pub fn visibleCount(self: ResultDiffView) usize;

    pub fn kindBadge(k: ResultRowDiffKind) []const u8;

    pub fn takeInspect(self: *ResultDiffView) ?usize;

    pub fn handleKey(self: *ResultDiffView, key: Key) bool;

    pub fn handleMouse(self: *ResultDiffView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ResultDiffView, area: Rect, buf: *Buffer) void;
};

pub const ResultRowDiffKind = enum {
    unchanged,
    modified,
    inserted,
    deleted,
};

pub const ResultDiffRow = struct {
    pk_key: []const u8,
    column_name: []const u8 = "*",
    left_value: []const u8 = "",
    right_value: []const u8 = "",
    diff_kind: ResultRowDiffKind = .modified,
};
```
