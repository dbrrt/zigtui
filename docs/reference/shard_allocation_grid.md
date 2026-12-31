# ShardAllocationGrid

`ShardAllocationGrid`: search/NoSQL index shards-by-nodes matrix coloring
primary (`[P]`), replica (`[R]`), relocating (`[~]`), and unassigned (`[!]`).

![ShardAllocationGrid](../screenshots/shard_allocation_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawShardAllocationGrid(s: *Stage) !void {
    try s.widget(zui.db.ShardAllocationGrid{
        .index_title = "Shards: recipes-search-v4",
        .unassigned_count = 1,
        .nodes = &.{
            .{ .node_label = "es-paris-01", .disk_pct = 62, .cells = &.{ .primary, .replica, .none, .relocating } },
            .{ .node_label = "es-lyon-02", .disk_pct = 74, .cells = &.{ .replica, .primary, .primary, .none } },
            .{ .node_label = "es-milan-03", .disk_pct = 88, .cells = &.{ .none, .none, .replica, .unassigned } },
        },
    });
}
```

## Reference

From [`src/widget/shard_allocation_grid.zig`](../../src/widget/shard_allocation_grid.zig).

```zig
pub const ShardAllocationGrid = struct {
    index_title: []const u8 = "Shards: recipes-search-v4",
    unassigned_count: u16 = 0,
    nodes: []const NodeShardRow = &.{},
    selected: usize = 0,
    reroute_requested: ?usize = null,
    show_disk_pct: bool = true,
    show_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No search nodes in cluster",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_success_style: Style = Style.default.withFg(.green).withBold(),
    replica_info_style: Style = Style.default.withFg(.cyan),
    relocating_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unassigned_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn relocatingCount(self: ShardAllocationGrid) usize;

    pub fn takeReroute(self: *ShardAllocationGrid) ?usize;

    pub fn handleKey(self: *ShardAllocationGrid, key: Key) bool;

    pub fn handleMouse(self: *ShardAllocationGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ShardAllocationGrid, area: Rect, buf: *Buffer) void;
};

pub const ShardPlacementKind = enum {
    none,
    primary,
    replica,
    relocating,
    unassigned,
};

pub const NodeShardRow = struct {
    node_label: []const u8,
    disk_pct: u8 = 54,
    cells: []const ShardPlacementKind = &.{},
};
```
