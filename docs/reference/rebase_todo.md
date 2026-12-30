# RebaseTodo

`RebaseTodo`: the commits of an interactive rebase, put in order and given
an action each.

![RebaseTodo](../screenshots/rebase_todo.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRebaseTodo(s: *Stage) !void {
    const steps = try s.once([_]zui.git.RebaseStep{
        .{ .id = "3f9a1c0", .subject = "Serve soup before tea" },
        .{ .id = "b27e4d8", .subject = "Fix typo in soup", .action = .fixup },
        .{ .id = "91c05be", .subject = "Add the table map", .action = .reword },
        .{ .id = "44d10aa", .subject = "Print orders for debugging", .action = .drop },
        .{ .id = "e70b352", .subject = "Count the open tables" },
        .{ .id = "0c8de19", .subject = "Count them once", .action = .squash },
    });
    try s.widget(zui.git.RebaseTodo{ .steps = steps, .selected = 2 });
}
```

## Reference

From [`src/widget/rebase_todo.zig`](../../src/widget/rebase_todo.zig).

```zig
pub const RebaseTodo = struct {
    /// The oldest first, as git has it. They are changed in place.
    steps: []RebaseStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    confirmed: bool = false,
    focused: bool = true,
    style: Style = .{},
    action_style: Style = Style.default.withFg(.cyan),
    problem_style: Style = Style.default.withFg(.red),
    id_style: Style = Style.default.withFg(.yellow),
    dropped_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether Enter was pressed on a list that git would take, once.
    pub fn takeConfirmed(self: *RebaseTodo) bool;

    /// The first step that is melded into the one before it while there is
    /// none.
    pub fn problemAt(self: RebaseTodo) ?usize;

    /// `p`, `r`, `e`, `s`, `f` and `d` set the action, as the first letter in
    /// git does. `K` and `J`, or Up and Down with Alt, move the commit.
    pub fn handleKey(self: *RebaseTodo, key: Key, area: Rect) bool;

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *RebaseTodo, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RebaseTodo, area: Rect, buf: *Buffer) void;
};

pub const RebaseStep = struct {
    action: Action = .pick,
    id: []const u8,
    subject: []const u8,

    pub const Action = enum { pick, reword, edit, squash, fixup, drop };
};
```
