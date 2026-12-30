# BranchList

`BranchList`: branches with how far each is behind and ahead of the main
one, as two bars from a middle line.

![BranchList](../screenshots/branch_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBranchList(s: *Stage) !void {
    try s.widget(zui.git.BranchList{
        .selected = 1,
        .branches = &.{
            .{ .name = "main", .current = true, .age = "2h" },
            .{ .name = "feature/cold-soup", .behind = 3, .ahead = 12, .age = "1d" },
            .{ .name = "feature/table-map", .behind = 24, .ahead = 7, .age = "5d" },
            .{ .name = "fix/lost-order", .ahead = 1, .age = "6d" },
            .{ .name = "menu-2024", .merged = true, .age = "3w" },
            .{ .name = "experiment/robot-waiter", .behind = 41, .ahead = 2, .age = "4mo" },
        },
    });
}
```

## Reference

From [`src/widget/branch_list.zig`](../../src/widget/branch_list.zig).

```zig
pub const BranchList = struct {
    branches: []const Branch = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// Columns of each of the two bars.
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    current_style: Style = Style.default.withBold(),
    behind_style: Style = Style.default.withFg(.red),
    ahead_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The branch to switch to, once.
    pub fn takePicked(self: *BranchList) ?usize;

    /// The arrow and paging keys move, and Enter picks.
    pub fn handleKey(self: *BranchList, key: Key, area: Rect) bool;

    /// A click selects, a double click picks, and the wheel scrolls.
    pub fn handleMouse(self: *BranchList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BranchList, area: Rect, buf: *Buffer) void;
};

pub const Branch = struct {
    name: []const u8,
    behind: u32 = 0,
    ahead: u32 = 0,
    /// Such as `3d`.
    age: []const u8 = "",
    current: bool = false,
    /// It is in the main branch already.
    merged: bool = false,
};
```
