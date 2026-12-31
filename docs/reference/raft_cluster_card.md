# RaftClusterCard

`RaftClusterCard`: consensus group card showing leader, term, commit index,
peer match indexes, lag entries, and election-timeout heartbeat bars.

![RaftClusterCard](../screenshots/raft_cluster_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRaftClusterCard(s: *Stage) !void {
    try s.widget(zui.db.RaftClusterCard{
        .group_name = "Raft: menu-kv-01",
        .term = 48,
        .commit_index = 12_840,
        .election_timeout_ms = 150,
        .peers = &.{
            .{ .node_id = "kv-paris-1", .role = .leader, .match_index = 12_840, .heartbeat_ms = 6 },
            .{ .node_id = "kv-lyon-2", .role = .follower, .match_index = 12_838, .heartbeat_ms = 42 },
            .{ .node_id = "kv-milan-3", .role = .follower, .match_index = 12_840, .heartbeat_ms = 28 },
        },
    });
}
```

## Reference

From [`src/widget/raft_cluster_card.zig`](../../src/widget/raft_cluster_card.zig).

```zig
pub const RaftClusterCard = struct {
    group_name: []const u8 = "Raft Group: menu-kv-shard-01",
    term: u64 = 42,
    commit_index: u64 = 984_210,
    election_timeout_ms: u16 = 150,
    peers: []const RaftPeerRow = &.{},
    selected: usize = 0,
    stepdown_requested: ?usize = null,
    show_timeout_bars: bool = true,
    show_match_lag: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Raft consensus peers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    leader_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    quorum_success_style: Style = Style.default.withFg(.green),
    lag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unreachable_danger_style: Style = Style.default.withFg(.red).withBold(),
    term_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthyVoterCount(self: RaftClusterCard) usize;

    pub fn hasQuorum(self: RaftClusterCard) bool;

    pub fn takeStepdown(self: *RaftClusterCard) ?usize;

    pub fn handleKey(self: *RaftClusterCard, key: Key) bool;

    pub fn handleMouse(self: *RaftClusterCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RaftClusterCard, area: Rect, buf: *Buffer) void;
};

pub const RaftPeerRole = enum {
    leader,
    follower,
    candidate,
    learner,
};

pub const RaftPeerRow = struct {
    node_id: []const u8,
    role: RaftPeerRole = .follower,
    match_index: u64 = 1000,
    heartbeat_ms: u16 = 18,
    healthy: bool = true,
};
```
