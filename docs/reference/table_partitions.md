# TablePartitions

`TablePartitions`: range/list/hash child partitions tree showing boundary
expressions, row counts, byte sizes, and attached/detaching status.

![TablePartitions](../screenshots/table_partitions.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTablePartitions(s: *Stage) !void {
    try s.widget(zui.db.TablePartitions{
        .parent_table = "Partitions: orders (RANGE service_day)",
        .partitions = &.{
            .{ .child_name = "orders_2026_04", .bound_expr = "2026-04", .rows_label = "4.8M", .size_label = "2.1GB", .state = .attached },
            .{ .child_name = "orders_2026_03", .bound_expr = "2026-03", .rows_label = "4.2M", .size_label = "1.9GB", .state = .attached },
            .{ .child_name = "orders_2025_10", .bound_expr = "2025-10", .rows_label = "3.1M", .size_label = "1.4GB", .state = .detaching },
        },
    });
}
```

## Reference

From [`src/widget/table_partitions.zig`](../../src/widget/table_partitions.zig).

```zig
pub const TablePartitions = struct {
    parent_table: []const u8 = "Partitions: orders (RANGE created_at)",
    partitions: []const ChildPartitionRow = &.{},
    selected: usize = 0,
    detach_requested: ?usize = null,
    show_bounds: bool = true,
    show_row_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No child partitions attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    attached_success_style: Style = Style.default.withFg(.green),
    default_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    detaching_danger_style: Style = Style.default.withFg(.red).withBold(),
    bound_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn detachingCount(self: TablePartitions) usize;

    pub fn takeDetach(self: *TablePartitions) ?usize;

    pub fn handleKey(self: *TablePartitions, key: Key) bool;

    pub fn handleMouse(self: *TablePartitions, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TablePartitions, area: Rect, buf: *Buffer) void;
};

pub const PartitionAttachState = enum {
    attached,
    default_bucket,
    detaching,
};

pub const ChildPartitionRow = struct {
    child_name: []const u8,
    bound_expr: []const u8,
    rows_label: []const u8 = "1.2M",
    size_label: []const u8 = "640MB",
    state: PartitionAttachState = .attached,
};
```
