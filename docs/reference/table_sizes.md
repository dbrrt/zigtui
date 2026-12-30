# TableSizes

`TableSizes`: database tables ranked by footprint with a stacked bar for
heap data (`━`), indexes (`═`), and bloat (`╌`), plus `v` to vacuum.

![TableSizes](../screenshots/table_sizes.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTableSizes(s: *Stage) !void {
    try s.widget(zui.db.TableSizes{
        .selected = 0,
        .tables = &.{
            .{ .name = "orders", .data_bytes = 536_870_912, .index_bytes = 134_217_728, .bloat_bytes = 67_108_864, .row_count = 1_400_000 },
            .{ .name = "line_items", .data_bytes = 268_435_456, .index_bytes = 100_663_296, .bloat_bytes = 16_777_216, .row_count = 4_200_000 },
            .{ .name = "receipts", .data_bytes = 134_217_728, .index_bytes = 33_554_432, .row_count = 890_000 },
            .{ .name = "dishes", .data_bytes = 8_388_608, .index_bytes = 2_097_152, .row_count = 420 },
        },
    });
}
```

## Reference

From [`src/widget/table_sizes.zig`](../../src/widget/table_sizes.zig).

```zig
pub const TableSizes = struct {
    tables: []const TableSize = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tables",
    focused: bool = true,
    style: Style = .{},
    data_style: Style = Style.default.withFg(.cyan),
    index_style: Style = Style.default.withFg(.blue),
    bloat_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, vacuum: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *TableSizes) ?Request;

    /// Enter inspects a table, and `v` requests `VACUUM` / analyze on it.
    pub fn handleKey(self: *TableSizes, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *TableSizes, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TableSizes, area: Rect, buf: *Buffer) void;
};

pub const TableSize = struct {
    name: []const u8,
    data_bytes: u64 = 0,
    index_bytes: u64 = 0,
    bloat_bytes: u64 = 0,
    row_count: u64 = 0,

    pub fn totalBytes(self: TableSize) u64;
};
```
