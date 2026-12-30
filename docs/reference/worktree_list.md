# WorktreeList

`WorktreeList`: linked working trees of a repository, with which branch
each has checked out and whether it has unfinished changes.

![WorktreeList](../screenshots/worktree_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorktreeList(s: *Stage) !void {
    try s.widget(zui.git.WorktreeList{
        .selected = 1,
        .worktrees = &.{
            .{ .branch = "main", .path = "~/kitchen", .is_current = true },
            .{ .branch = "winter-menu", .path = "~/kitchen-winter", .is_dirty = true },
            .{ .branch = "hotfix-bill", .path = "~/kitchen-hotfix", .is_locked = true },
            .{ .head = "9c4a12f", .path = "~/kitchen-tasting" },
        },
    });
}
```

## Reference

From [`src/widget/worktree_list.zig`](../../src/widget/worktree_list.zig).

```zig
pub const WorktreeList = struct {
    worktrees: []const Worktree = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.green).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, add, toggle_lock: usize, remove: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *WorktreeList) ?Request;

    /// Enter opens a worktree, `n` asks to add one, `l` locks or unlocks, and
    /// `x` or Delete asks to remove it.
    pub fn handleKey(self: *WorktreeList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *WorktreeList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WorktreeList, area: Rect, buf: *Buffer) void;
};

pub const Worktree = struct {
    path: []const u8,
    branch: []const u8 = "",
    /// Commit shown when detached.
    head: []const u8 = "",
    is_current: bool = false,
    is_dirty: bool = false,
    is_locked: bool = false,
};
```
