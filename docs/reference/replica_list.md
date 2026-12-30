# ReplicaList

`ReplicaList`: database primary and read replicas with replication role,
WAL lag, and keys to inspect, pause replay, or promote a standby.

![ReplicaList](../screenshots/replica_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReplicaList(s: *Stage) !void {
    try s.widget(zui.db.ReplicaList{
        .selected = 2,
        .replicas = &.{
            .{ .name = "orders-0", .role = .primary, .region = "tokyo-a" },
            .{ .name = "orders-1", .role = .sync, .region = "tokyo-b", .lag_ms = 3 },
            .{ .name = "orders-2", .role = .async, .state = .lagging, .region = "osaka-a", .lag_ms = 2_400, .lag_bytes = 3_145_728 },
            .{ .name = "analytics-0", .role = .async, .state = .paused, .region = "tokyo-c", .lag_ms = 45_000, .lag_bytes = 18_874_368 },
        },
    });
}
```

## Reference

From [`src/widget/replica_list.zig`](../../src/widget/replica_list.zig).

```zig
pub const ReplicaList = struct {
    replicas: []const ReplicaNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    primary_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, promote: usize, toggle_replay: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ReplicaList) ?Request;

    /// Worst replication delay in milliseconds across standby nodes.
    pub fn maxLagMs(self: ReplicaList) u64;

    /// Enter inspects a node, `p` promotes a standby, and Space pauses or
    /// resumes WAL replay.
    pub fn handleKey(self: *ReplicaList, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ReplicaList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReplicaList, area: Rect, buf: *Buffer) void;
};

pub const ReplicaNode = struct {
    name: []const u8,
    role: enum { primary, sync, async } = .async,
    state: enum { streaming, lagging, paused, offline } = .streaming,
    region: []const u8 = "",
    lag_ms: u64 = 0,
    lag_bytes: u64 = 0,
};
```
