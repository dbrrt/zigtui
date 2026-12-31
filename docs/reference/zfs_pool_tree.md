# ZfsPoolTree

`ZfsPoolTree`: OpenZFS pool vdev hierarchy (`mirror`, `raidz2`, `cache`,
`log`) tracking `R`/`W`/`CKSUM` error counters, scrub status, and vdev state.

![ZfsPoolTree](../screenshots/zfs_pool_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawZfsPoolTree(s: *Stage) !void {
    try s.widget(zui.sys.ZfsPoolTree{
        .pool_title = "zpool: cellar_tank (scrub 84%)",
        .vdevs = &.{
            .{ .depth = 0, .vdev_name = "raidz2-0", .alloc_note = "3.8T/8T", .health = .degraded_resilver },
            .{ .depth = 1, .vdev_name = "nvme0n1", .alloc_note = "OK", .health = .online },
            .{ .depth = 1, .vdev_name = "nvme2n1", .cksum_errs = 4, .alloc_note = "resilv", .health = .degraded_resilver },
        },
    });
}
```

## Reference

From [`src/widget/zfs_pool_tree.zig`](../../src/widget/zfs_pool_tree.zig).

```zig
pub const ZfsPoolTree = struct {
    pool_title: []const u8 = "zpool: tank (scrub 82% @ 1.4G/s)",
    vdevs: []const ZfsVdevNodeRow = &.{},
    selected: usize = 0,
    scrub_requested: ?usize = null,
    show_err_triplets: bool = true,
    show_alloc: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ZFS pool vdevs imported",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    online_success_style: Style = Style.default.withFg(.green).withBold(),
    degraded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    faulted_danger_style: Style = Style.default.withFg(.red).withBold(),
    alloc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthBadge(h: ZfsVdevHealth) []const u8;

    pub fn nonOnlineCount(self: ZfsPoolTree) usize;

    pub fn takeScrub(self: *ZfsPoolTree) ?usize;

    pub fn handleKey(self: *ZfsPoolTree, key: Key) bool;

    pub fn handleMouse(self: *ZfsPoolTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ZfsPoolTree, area: Rect, buf: *Buffer) void;
};

pub const ZfsVdevHealth = enum {
    online,
    degraded_resilver,
    faulted_offline,
};

pub const ZfsVdevNodeRow = struct {
    depth: u8 = 0,
    vdev_name: []const u8,
    read_errs: u16 = 0,
    write_errs: u16 = 0,
    cksum_errs: u16 = 0,
    alloc_note: []const u8 = "",
    health: ZfsVdevHealth = .online,
};
```
