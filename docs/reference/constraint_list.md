# ConstraintList

`ConstraintList`: primary, foreign, unique, and `CHECK` constraints table
with `VALID`/`NOT VALID` state, referenced target, and `ON DELETE` action.

![ConstraintList](../screenshots/constraint_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConstraintList(s: *Stage) !void {
    try s.widget(zui.db.ConstraintList{
        .table_title = "Constraints: public.order_lines",
        .constraints = &.{
            .{ .constraint_name = "order_lines_pkey", .kind = .primary_key, .definition_summary = "id", .validated = true },
            .{ .constraint_name = "fk_order_ticket", .kind = .foreign_key, .definition_summary = "order_id▸orders", .on_delete_rule = "CASCADE", .validated = true },
            .{ .constraint_name = "fk_menu_dish", .kind = .foreign_key, .definition_summary = "dish_id▸dishes", .on_delete_rule = "RESTRICT", .validated = false },
        },
    });
}
```

## Reference

From [`src/widget/constraint_list.zig`](../../src/widget/constraint_list.zig).

```zig
pub const ConstraintList = struct {
    table_title: []const u8 = "Constraints: public.order_lines",
    constraints: []const TableConstraintRow = &.{},
    selected: usize = 0,
    validate_requested: ?usize = null,
    show_on_delete: bool = true,
    show_validation: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No table constraints defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green),
    not_valid_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan).withBold(),
    cascade_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: DbConstraintKind) []const u8;

    pub fn unvalidatedCount(self: ConstraintList) usize;

    pub fn takeValidate(self: *ConstraintList) ?usize;

    pub fn handleKey(self: *ConstraintList, key: Key) bool;

    pub fn handleMouse(self: *ConstraintList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConstraintList, area: Rect, buf: *Buffer) void;
};

pub const DbConstraintKind = enum {
    primary_key,
    foreign_key,
    unique_key,
    check_expr,
};

pub const TableConstraintRow = struct {
    constraint_name: []const u8,
    kind: DbConstraintKind = .foreign_key,
    definition_summary: []const u8,
    on_delete_rule: []const u8 = "",
    validated: bool = true,
};
```
