# RowChanges

`RowChanges`: edits to a table that are not saved yet, with the old and the
new values, to keep or drop them one by one.

![RowChanges](../screenshots/row_changes.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRowChanges(s: *Stage) !void {
    const dropped = try s.once([_]bool{ false, false, true });
    try s.widget(zui.db.RowChanges{
        .dropped = dropped,
        .selected = 2,
        .changes = &.{
            .{ .key = "orders 214", .items = &.{
                .{ .column = "table_id", .old = "7", .new = "9" },
                .{ .column = "note", .old = "no egg", .new = "no egg, extra broth" },
            } },
            .{ .key = "orders 218", .kind = .insert, .items = &.{
                .{ .column = "table_id", .new = "3" },
            } },
            .{ .key = "orders 190", .kind = .delete },
        },
    });
}
```

## Reference

From [`src/widget/row_changes.zig`](../../src/widget/row_changes.zig).

```zig
pub const RowChanges = struct {
    changes: []const ChangedRow = &.{},
    /// Which of the changes to leave out. Space turns them on and off.
    dropped: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    insert_style: Style = Style.default.withFg(.green),
    update_style: Style = Style.default.withFg(.yellow),
    delete_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Changes that would be saved.
    pub fn kept(self: RowChanges) usize;

    /// Space drops the change under the cursor or takes it back in.
    pub fn handleKey(self: *RowChanges, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *RowChanges, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RowChanges, area: Rect, buf: *Buffer) void;
};

pub const ChangedValue = struct {
    column: []const u8,
    /// Null for a row that is new.
    old: ?[]const u8 = null,
    /// Null for a row that is deleted.
    new: ?[]const u8 = null,
};

pub const ChangedRow = struct {
    /// Names the row, such as its key.
    key: []const u8,
    kind: enum { insert, update, delete } = .update,
    items: []const ChangedValue = &.{},
};
```
