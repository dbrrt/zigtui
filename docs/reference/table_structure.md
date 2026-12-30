# TableStructure

`TableStructure`: the columns of a database table, with their types and
keys, and what they refer to.

![TableStructure](../screenshots/table_structure.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTableStructure(s: *Stage) !void {
    try s.widget(zui.db.TableStructure{
        .selected = 1,
        .columns = &.{
            .{ .name = "id", .type = "bigint", .key = .primary, .default = "next order" },
            .{ .name = "table_id", .type = "bigint", .key = .foreign, .refers_to = "tables.id" },
            .{ .name = "waiter_id", .type = "bigint", .key = .foreign, .refers_to = "staff.id", .nullable = true },
            .{ .name = "number", .type = "varchar(12)", .key = .unique },
            .{ .name = "placed_at", .type = "timestamptz", .key = .indexed, .default = "now()" },
            .{ .name = "note", .type = "text", .nullable = true },
        },
    });
}
```

## Reference

From [`src/widget/table_structure.zig`](../../src/widget/table_structure.zig).

```zig
pub const TableStructure = struct {
    columns: []const TableColumn = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The column that was opened.
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow),
    type_style: Style = Style.default.withFg(.cyan),
    link_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *TableStructure) ?usize;

    /// Enter opens a column, for example the table it refers to.
    pub fn handleKey(self: *TableStructure, key: Key, area: Rect) bool;

    /// A double click opens a column, and the wheel scrolls.
    pub fn handleMouse(self: *TableStructure, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TableStructure, area: Rect, buf: *Buffer) void;
};

pub const TableColumn = struct {
    name: []const u8,
    type: []const u8 = "",
    key: enum { none, primary, unique, foreign, indexed } = .none,
    nullable: bool = false,
    default: []const u8 = "",
    /// Such as `tables.id`, for a foreign key.
    refers_to: []const u8 = "",
};
```
