# DeadlockGraph

`DeadlockGraph`: wait-for transaction cycle viewer showing blocked PIDs,
held lock modes, chosen deadlock victim marker, and SQL snippets.

![DeadlockGraph](../screenshots/deadlock_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDeadlockGraph(s: *Stage) !void {
    try s.widget(zui.db.DeadlockGraph{
        .cycle_title = "Deadlock #14: pg-recipes",
        .detected_age = "0.8s ago",
        .edges = &.{
            .{ .waiter_pid = 4812, .blocker_pid = 4905, .lock_mode = "RowExcl", .target_rel = "stock", .sql_snippet = "UPDATE stock SET flour=flour-2" },
            .{ .waiter_pid = 4905, .blocker_pid = 5102, .lock_mode = "Share", .target_rel = "orders", .sql_snippet = "SELECT * FROM orders FOR SHARE" },
            .{ .waiter_pid = 5102, .blocker_pid = 4812, .lock_mode = "RowExcl", .target_rel = "tickets", .sql_snippet = "UPDATE tickets SET fired=true", .is_victim = true },
        },
    });
}
```

## Reference

From [`src/widget/deadlock_graph.zig`](../../src/widget/deadlock_graph.zig).

```zig
pub const DeadlockGraph = struct {
    cycle_title: []const u8 = "Deadlock Cycle #14 (pg-recipes)",
    detected_age: []const u8 = "1.2s ago",
    edges: []const DeadlockEdgeRow = &.{},
    selected: usize = 0,
    kill_requested: ?usize = null,
    show_lock_modes: bool = true,
    show_sql: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No deadlock wait-for cycles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    victim_danger_style: Style = Style.default.withFg(.red).withBold(),
    wait_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pid_info_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn victimPid(self: DeadlockGraph) ?u32;

    pub fn takeKill(self: *DeadlockGraph) ?usize;

    pub fn handleKey(self: *DeadlockGraph, key: Key) bool;

    pub fn handleMouse(self: *DeadlockGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DeadlockGraph, area: Rect, buf: *Buffer) void;
};

pub const DeadlockEdgeRow = struct {
    waiter_pid: u32,
    blocker_pid: u32,
    lock_mode: []const u8 = "RowExclusive",
    target_rel: []const u8 = "orders",
    sql_snippet: []const u8,
    is_victim: bool = false,
};
```
