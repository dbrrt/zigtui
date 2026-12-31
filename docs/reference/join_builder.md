# JoinBuilder

`JoinBuilder`: visual SQL table-join list pairing left/right keys, join type
(`INNER`/`LEFT`/`RIGHT`/`FULL`/`CROSS`), and cardinality/fan-out hint.

![JoinBuilder](../screenshots/join_builder.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJoinBuilder(s: *Stage) !void {
    try s.widget(zui.db.JoinBuilder{
        .base_table = "FROM orders o",
        .joins = &.{
            .{ .target_table = "dining_tables t", .on_predicate = "o.table_id=t.id", .join_kind = .inner, .cardinality_hint = "N:1" },
            .{ .target_table = "order_lines l", .on_predicate = "o.id=l.order_id", .join_kind = .left_outer, .cardinality_hint = "1:N", .fanout_risk = true },
            .{ .target_table = "wine_pairings w", .on_predicate = "l.sku=w.dish_sku", .join_kind = .left_outer, .cardinality_hint = "N:1" },
        },
    });
}
```

## Reference

From [`src/widget/join_builder.zig`](../../src/widget/join_builder.zig).

```zig
pub const JoinBuilder = struct {
    base_table: []const u8 = "FROM orders o",
    joins: []const JoinClauseRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_cardinality: bool = true,
    show_predicates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SQL join clauses configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    fanout_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    join_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    key_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn joinKeyword(k: SqlJoinKind) []const u8;

    pub fn fanoutRiskCount(self: JoinBuilder) usize;

    pub fn takeEdit(self: *JoinBuilder) ?usize;

    pub fn handleKey(self: *JoinBuilder, key: Key) bool;

    pub fn handleMouse(self: *JoinBuilder, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JoinBuilder, area: Rect, buf: *Buffer) void;
};

pub const SqlJoinKind = enum {
    inner,
    left_outer,
    right_outer,
    full_outer,
    cross,
};

pub const JoinClauseRow = struct {
    target_table: []const u8,
    on_predicate: []const u8,
    join_kind: SqlJoinKind = .inner,
    cardinality_hint: []const u8 = "N:1",
    fanout_risk: bool = false,
};
```
