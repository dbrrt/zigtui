# DataGrid

`DataGrid`: a table with cells that are edited in place.

The grid never changes your data. It gives the new text to `commit`,
which stores it, or returns what is wrong with it:

```zig
fn commit(context: *anyopaque, row: usize, column: usize, text: []const u8) ?[]const u8 {
    const orders: *Orders = @ptrCast(@alignCast(context));
    orders.items[row].count = std.fmt.parseInt(u32, text, 10) catch return "Not a number";
    return null;
}
```

With memory for it in `history`, Ctrl+Z takes back saved cells. That goes
through `commit` too, with the text the cell showed before.

![DataGrid](../screenshots/data_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDataGrid(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    const Orders = struct {
        fn commit(_: *anyopaque, _: usize, _: usize, _: []const u8) ?[]const u8 {
            return "Not a number";
        }
        fn isChanged(_: *anyopaque, row: usize, column: usize) bool {
            return row == 0 and column == 1;
        }
    };
    const grid = try s.keep(@as(zui.DataGrid, .{
        .table = .{
            .columns = &.{ .{ .title = "Dish" }, .{ .title = "Count", .width = .{ .length = 7 } }, .{ .title = "Price", .width = .{ .length = 5 }, .alignment = .right } },
            .rows = &.{ &.{ "Ramen", "3", "12" }, &.{ "Tacos", "2", "9" }, &.{ "Tea", "1", "3" } },
            .selected = 1,
            .selected_column = 1,
        },
        .input = input,
        .focused = true,
        .context = input,
        .commit = Orders.commit,
        .isChanged = Orders.isChanged,
    }));
    if (s.first) {
        for ("two") |c| _ = try grid.handleKey(.{ .code = .{ .char = c } }, s.area);
        _ = try grid.handleKey(.{ .code = .enter }, s.area);
    }
    try s.show(grid, s.area);
}
```

## Reference

From [`src/widget/data_grid.zig`](../../src/widget/data_grid.zig).

```zig
pub const DataGrid = struct {
    /// Shows the data. Use `cells`, `rows` or a `source` as usual. Rows and
    /// columns are given to the functions as in the data, not as shown.
    table: Table,
    /// Holds the text while a cell is edited.
    input: *TextInput,
    context: *anyopaque,
    commit: *const fn (context: *anyopaque, row: usize, column: usize, text: []const u8) ?[]const u8,
    /// Marks cells that differ from what is saved.
    isChanged: ?*const fn (context: *anyopaque, row: usize, column: usize) bool = null,
    /// Which columns can be edited, one flag each. Empty for all.
    editable: []const bool = &.{},
    editing: bool = false,
    /// What was wrong with the last text.
    error_message: ?[]const u8 = null,
    /// Memory for undo, one entry for each saved cell. When it is full, the
    /// oldest is forgotten. Empty for no undo.
    history: []Change = &.{},
    /// Changes in `history` that can be undone. Those after it can be redone.
    done: usize = 0,
    /// Changes in `history`.
    recorded: usize = 0,
    focused: bool = false,
    input_style: Style = Style.default.withUnderline(),
    changed_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red),

    /// Bytes of a cell that can be edited.
    pub const max_text = 512;

    /// A saved cell, with the text that undo or redo puts back.
    pub const Change = struct {
        row: usize = 0,
        column: usize = 0,
        len: usize = 0,
        bytes: [max_text]u8 = undefined,
    };

    /// Starts editing the selected cell, with the text it shows.
    pub fn edit(self: *DataGrid) !void;

    /// Hands the text over. Returns whether it was taken.
    pub fn save(self: *DataGrid) bool;

    /// Forgets what could be undone. Call it when rows were added, removed or
    /// moved in the data, because changes are kept by row.
    pub fn forgetChanges(self: *DataGrid) void;

    /// Puts back the text of the last saved cell, and selects that cell.
    /// Returns whether it did. `commit` can refuse, and then its message shows.
    pub fn undo(self: *DataGrid) bool;

    /// Saves again what was undone last. Returns whether it did.
    pub fn redo(self: *DataGrid) bool;

    pub fn cancel(self: *DataGrid) void;

    /// Arrows move between cells. Enter or F2 edits, and typing replaces the
    /// text of the cell. While editing, Enter saves and goes down, Tab saves
    /// and goes right, and Escape cancels. With a `history`, Ctrl+Z undoes a
    /// saved cell and Ctrl+Y redoes it. Returns whether the key was consumed.
    /// `area` is the one passed to `render`.
    pub fn handleKey(self: *DataGrid, key: Key, area: Rect) !bool;

    /// A press selects a cell, and a second one edits it. One elsewhere
    /// saves the open cell first. Returns whether the event was consumed.
    pub fn handleMouse(self: *DataGrid, event: MouseEvent, area: Rect) !bool;

    pub fn cursorPosition(self: *const DataGrid, area: Rect) ?geometry.Position;

    pub fn render(self: DataGrid, area: Rect, buf: *Buffer) void;
};
```
