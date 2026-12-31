# GitopsSyncTree

`GitopsSyncTree`: reconciled GitOps resource tree coloring `Synced`/`OutOfSync`
drift alongside `Healthy`/`Progressing`/`Degraded` runtime state.

![GitopsSyncTree](../screenshots/gitops_sync_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGitopsSyncTree(s: *Stage) !void {
    try s.widget(zui.ops.GitopsSyncTree{
        .app_name = "GitOps: bistro-prod",
        .target_rev = "a4f91c2",
        .nodes = &.{
            .{ .kind = "App", .name = "bistro-order", .depth = 0, .sync = .out_of_sync, .health = .progressing, .revision = "a4f91c2" },
            .{ .kind = "Deploy", .name = "order-api", .depth = 1, .sync = .synced, .health = .healthy, .revision = "a4f91c2" },
            .{ .kind = "CM", .name = "menu-flags", .depth = 1, .sync = .out_of_sync, .health = .healthy, .revision = "8d12e4b" },
            .{ .kind = "Sts", .name = "pg-recipes", .depth = 1, .sync = .synced, .health = .healthy, .revision = "a4f91c2" },
        },
    });
}
```

## Reference

From [`src/widget/gitops_sync_tree.zig`](../../src/widget/gitops_sync_tree.zig).

```zig
pub const GitopsSyncTree = struct {
    app_name: []const u8 = "GitOps: bistro-prod",
    target_rev: []const u8 = "a4f91c2",
    nodes: []const GitopsResourceNode = &.{},
    selected: usize = 0,
    sync_requested: ?usize = null,
    show_health: bool = true,
    show_revisions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GitOps resources tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    synced_success_style: Style = Style.default.withFg(.green),
    drift_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    degraded_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outOfSyncCount(self: GitopsSyncTree) usize;

    pub fn takeSyncRequest(self: *GitopsSyncTree) ?usize;

    pub fn handleKey(self: *GitopsSyncTree, key: Key) bool;

    pub fn handleMouse(self: *GitopsSyncTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GitopsSyncTree, area: Rect, buf: *Buffer) void;
};

pub const GitopsSyncState = enum {
    synced,
    out_of_sync,
    unknown,
};

pub const GitopsHealthState = enum {
    healthy,
    progressing,
    degraded,
};

pub const GitopsResourceNode = struct {
    kind: []const u8 = "Deploy",
    name: []const u8,
    depth: u8 = 0,
    sync: GitopsSyncState = .synced,
    health: GitopsHealthState = .healthy,
    revision: []const u8 = "HEAD",
};
```
