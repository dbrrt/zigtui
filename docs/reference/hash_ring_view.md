# HashRingView

`HashRingView`: consistent-hashing token ring plotting virtual-node
ownership shares, hot-shard skew warnings, and active rebalancing moves.

![HashRingView](../screenshots/hash_ring_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHashRingView(s: *Stage) !void {
    try s.widget(zui.db.HashRingView{
        .ring_title = "Hash Ring: menu-cache",
        .nodes = &.{
            .{ .node_name = "cache-paris-a", .vnodes = 256, .ownership_pct = 48, .moving_vnodes = -32, .hot_skew = true },
            .{ .node_name = "cache-lyon-b", .vnodes = 256, .ownership_pct = 26, .moving_vnodes = 16 },
            .{ .node_name = "cache-milan-c", .vnodes = 256, .ownership_pct = 26, .moving_vnodes = 16 },
        },
    });
}
```

## Reference

From [`src/widget/hash_ring_view.zig`](../../src/widget/hash_ring_view.zig).

```zig
pub const HashRingView = struct {
    ring_title: []const u8 = "Consistent Hash Ring: order-cache",
    nodes: []const HashRingNodeRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_vnode_counts: bool = true,
    show_ring_bar: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes joined to consistent hash ring",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    moving_info_style: Style = Style.default.withFg(.cyan).withBold(),
    skew_danger_style: Style = Style.default.withFg(.red).withBold(),
    ring_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn skewedNodeCount(self: HashRingView) usize;

    pub fn totalVnodes(self: HashRingView) u32;

    pub fn takeRebalance(self: *HashRingView) ?usize;

    pub fn handleKey(self: *HashRingView, key: Key) bool;

    pub fn handleMouse(self: *HashRingView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HashRingView, area: Rect, buf: *Buffer) void;
};

pub const HashRingNodeRow = struct {
    node_name: []const u8,
    vnodes: u16 = 256,
    ownership_pct: u8 = 25,
    ops_per_sec: u32 = 12_000,
    moving_vnodes: i16 = 0,
    hot_skew: bool = false,
};
```
