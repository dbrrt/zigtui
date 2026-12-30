# IndexList

`IndexList`: the indexes on a database table, with their columns, disk size
and whether queries ever use them.

![IndexList](../screenshots/index_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIndexList(s: *Stage) !void {
    try s.widget(zui.db.IndexList{
        .selected = 2,
        .indexes = &.{
            .{ .name = "orders_pkey", .columns = "(id)", .kind = .primary, .bytes = 14_600_000, .scans = 182_000 },
            .{ .name = "orders_table_open", .columns = "(table_no) WHERE open", .kind = .partial, .bytes = 2_100_000, .scans = 49_300 },
            .{ .name = "orders_coupon_idx", .columns = "(coupon_code)", .bytes = 38_400_000, .scans = 0 },
            .{ .name = "dishes_slug_key", .columns = "(slug)", .kind = .unique, .bytes = 640_000, .scans = 12_800 },
        },
    });
}
```

## Reference

From [`src/widget/index_list.zig`](../../src/widget/index_list.zig).

```zig
pub const IndexList = struct {
    indexes: []const TableIndex = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, drop: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *IndexList) ?Request;

    /// Enter inspects an index, and `x` or Delete asks to drop a non-primary
    /// index.
    pub fn handleKey(self: *IndexList, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *IndexList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IndexList, area: Rect, buf: *Buffer) void;
};

pub const TableIndex = struct {
    name: []const u8,
    columns: []const u8,
    kind: enum { primary, unique, index, partial } = .index,
    bytes: u64 = 0,
    scans: u64 = 0,
};
```
