# GroupedTable

`GroupedTable`: rows under headings that fold, with subtotals.

![GroupedTable](../screenshots/grouped_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGroupedTable(s: *Stage) !void {
    const Menu = struct {
        const rows = [_][2][]const u8{ .{ "Ramen", "12.00" }, .{ "Tacos", "9.00" }, .{ "Tea", "3.00" }, .{ "Wine", "7.00" } };
        fn cellAt(_: *const anyopaque, row: usize, column: usize, _: []u8) zui.Content {
            return .{ .text = rows[row][column] };
        }
    };
    const folded = try s.keep([_]bool{ false, false, true });
    try s.widget(zui.GroupedTable{
        .columns = &.{ .{ .title = "Order" }, .{ .title = "Price", .width = .{ .length = 7 }, .alignment = .right } },
        .source = .{ .context = folded, .count = 4, .cellAt = Menu.cellAt },
        .groups = &.{
            .{ .title = "Mains", .first = 0, .count = 2, .totals = &.{ "", "21.00" } },
            .{ .title = "Drinks", .first = 2, .count = 1, .totals = &.{ "", "3.00" } },
            .{ .title = "Bar", .first = 3, .count = 1, .totals = &.{ "", "7.00" } },
        },
        .folded = folded,
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/grouped_table.zig`](../../src/widget/grouped_table.zig).

```zig
pub const GroupedTable = struct {
    columns: []const table_mod.TableColumn,
    source: table_mod.TableSource,
    groups: []const TableGroup,
    /// Which groups are folded, one flag each, owned by the caller.
    folded: []bool,
    /// Row as shown, headings included.
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    heading_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",

    pub const Row = union(enum) {
        /// Index of a group.
        heading: usize,
        /// Index in the source.
        data: usize,
    };

    pub fn rowCount(self: *const GroupedTable) usize;

    /// What is at a row as shown.
    pub fn rowAt(self: *const GroupedTable, index: usize) ?Row;

    pub fn setFolded(self: *GroupedTable, group: usize, folded: bool) void;

    /// Up, Down and paging move. On a heading, Enter and Space fold, Right
    /// opens and Left closes, and Left on a row goes to its heading. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *GroupedTable, key: Key, area: Rect) bool;

    /// A left press selects, and folds when it is on the symbol of a
    /// heading. The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *GroupedTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GroupedTable, area: Rect, buf: *Buffer) void;
};

pub const TableGroup = struct {
    title: []const u8,
    /// The rows of the source that belong to it.
    first: usize,
    count: usize,
    /// Subtotals, one per column. That of the first column is not shown,
    /// as the title goes there.
    totals: []const []const u8 = &.{},
};
```
