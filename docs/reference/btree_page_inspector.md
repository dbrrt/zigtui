# BtreePageInspector

`BtreePageInspector`: B-tree index/heap 8KiB page layout diagram showing
header, line pointers, free-space hole, fillfactor, and tuple keys.

![BtreePageInspector](../screenshots/btree_page_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBtreePageInspector(s: *Stage) !void {
    try s.widget(zui.db.BtreePageInspector{
        .relation_label = "B-tree: orders_ts_idx #184",
        .page_bytes = 8192,
        .free_hole_bytes = 2240,
        .fillfactor_pct = 90,
        .slots = &.{
            .{ .lp_index = 1, .key_repr = "hi='2026-04-20T21:00'", .ctid_repr = "(0,1)", .byte_len = 40, .state = .high_key },
            .{ .lp_index = 2, .key_repr = "k='2026-04-20T20:58'", .ctid_repr = "(94,2)", .byte_len = 48, .state = .live },
            .{ .lp_index = 3, .key_repr = "k='2026-04-20T20:57'", .ctid_repr = "(93,8)", .byte_len = 48, .state = .dead },
            .{ .lp_index = 4, .key_repr = "k='2026-04-20T20:55'", .ctid_repr = "(91,5)", .byte_len = 48, .state = .live },
        },
    });
}
```

## Reference

From [`src/widget/btree_page_inspector.zig`](../../src/widget/btree_page_inspector.zig).

```zig
pub const BtreePageInspector = struct {
    relation_label: []const u8 = "B-tree: orders_created_idx blk#184",
    page_bytes: u16 = 8192,
    free_hole_bytes: u16 = 2140,
    fillfactor_pct: u8 = 90,
    slots: []const BtreeTupleSlot = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_layout_bar: bool = true,
    show_ctids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty B-tree page",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green),
    dead_danger_style: Style = Style.default.withFg(.red).withBold(),
    hikey_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ptr_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn freeHolePct(self: BtreePageInspector) u8;

    pub fn deadTupleCount(self: BtreePageInspector) usize;

    pub fn takeJump(self: *BtreePageInspector) ?usize;

    pub fn handleKey(self: *BtreePageInspector, key: Key) bool;

    pub fn handleMouse(self: *BtreePageInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BtreePageInspector, area: Rect, buf: *Buffer) void;
};

pub const PageSlotState = enum {
    live,
    dead,
    high_key,
};

pub const BtreeTupleSlot = struct {
    lp_index: u16,
    key_repr: []const u8,
    ctid_repr: []const u8 = "(42,1)",
    byte_len: u16 = 48,
    state: PageSlotState = .live,
};
```
