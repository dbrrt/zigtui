# MigrationList

`MigrationList`: steps that change a database, which of them ran, and which
would run to get to the one under the cursor.

![MigrationList](../screenshots/migration_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMigrationList(s: *Stage) !void {
    try s.widget(zui.db.MigrationList{
        .selected = 4,
        .migrations = &.{
            .{ .id = "0011", .name = "create tables", .state = .applied, .age = "1y" },
            .{ .id = "0012", .name = "create orders", .state = .applied, .age = "1y" },
            .{ .id = "0013", .name = "index placed_at", .state = .changed, .age = "3w" },
            .{ .id = "0014", .name = "add waiter to orders" },
            .{ .id = "0015", .name = "drop paper receipts", .one_way = true },
            .{ .id = "0016", .name = "split bills" },
        },
    });
}
```

## Reference

From [`src/widget/migration_list.zig`](../../src/widget/migration_list.zig).

```zig
pub const MigrationList = struct {
    /// The oldest first.
    migrations: []const Migration = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The database is to end up right after this one.
    target: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    applied_style: Style = Style.default.withFg(.green),
    pending_style: Style = Style.default.withFg(.blue),
    failed_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Direction = enum { none, up, down };

    /// What Enter asked for, once.
    pub fn takeTarget(self: *MigrationList) ?usize;

    /// What would happen to a migration on the way to the selected one.
    pub fn planned(self: MigrationList, i: usize) Direction;

    /// Enter asks to migrate up or down to the selected one.
    pub fn handleKey(self: *MigrationList, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *MigrationList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MigrationList, area: Rect, buf: *Buffer) void;
};

pub const Migration = struct {
    id: []const u8,
    name: []const u8 = "",
    state: enum { pending, applied, failed, changed } = .pending,
    /// When it ran.
    age: []const u8 = "",
    /// It cannot be undone.
    one_way: bool = false,
};
```
