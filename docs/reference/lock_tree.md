# LockTree

`LockTree`: sessions of a database that wait for each other, below the one
that holds them up. A circle of them is a deadlock.

![LockTree](../screenshots/lock_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLockTree(s: *Stage) !void {
    try s.widget(zui.db.LockTree{
        .sessions = &.{
            .{ .id = "4127", .query = "idle in transaction", .object = "orders", .ms = 312_000 },
            .{ .id = "4130", .query = "update orders set paid", .object = "orders", .waits_for = 0, .ms = 290_000 },
            .{ .id = "4144", .query = "alter table orders", .object = "orders", .waits_for = 0, .ms = 121_000 },
            .{ .id = "4151", .query = "select from orders", .object = "orders", .waits_for = 2, .ms = 118_000 },
            .{ .id = "4139", .query = "select from staff", .object = "staff", .ms = 40 },
        },
    });
}
```

## Reference

From [`src/widget/lock_tree.zig`](../../src/widget/lock_tree.zig).

```zig
pub const LockTree = struct {
    sessions: []const LockSession = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The index in `sessions` of the one to end.
    kill: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    holder_style: Style = Style.default.withFg(.red),
    waiting_style: Style = Style.default.withFg(.yellow),
    object_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeKill(self: *LockTree) ?usize;

    /// The session in a row: the trees first, then those in or behind a circle.
    pub fn sessionAt(self: LockTree, row: usize) ?usize;

    /// `x` asks to end the selected session.
    pub fn handleKey(self: *LockTree, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *LockTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LockTree, area: Rect, buf: *Buffer) void;
};

pub const LockSession = struct {
    id: []const u8,
    /// What it runs, or that it is idle.
    query: []const u8 = "",
    /// The table or row it holds or waits for.
    object: []const u8 = "",
    ms: u64 = 0,
    /// The index of the session it waits for.
    waits_for: ?usize = null,
};
```
