# LakehouseSnapshots

`LakehouseSnapshots`: Iceberg/Delta table time-travel log listing snapshot
ID, operation (`append` / `overwrite` / `compact`), added files, and rows.

![LakehouseSnapshots](../screenshots/lakehouse_snapshots.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLakehouseSnapshots(s: *Stage) !void {
    try s.widget(zui.db.LakehouseSnapshots{
        .table_title = "Iceberg Snapshots: lake.orders",
        .snapshots = &.{
            .{ .snapshot_id = "89140229104", .op = .append, .added_files = 18, .delta_rows_label = "+142k", .age_label = "4m", .is_current_head = true },
            .{ .snapshot_id = "89139804512", .op = .compact_replace, .added_files = 4, .delta_rows_label = "+0", .age_label = "1h" },
            .{ .snapshot_id = "89138110249", .op = .overwrite, .added_files = 29, .delta_rows_label = "+610k", .age_label = "6h" },
        },
    });
}
```

## Reference

From [`src/widget/lakehouse_snapshots.zig`](../../src/widget/lakehouse_snapshots.zig).

```zig
pub const LakehouseSnapshots = struct {
    table_title: []const u8 = "Iceberg Snapshots: lake.orders",
    snapshots: []const LakehouseSnapshotRow = &.{},
    selected: usize = 0,
    timetravel_requested: ?usize = null,
    show_file_deltas: bool = true,
    show_row_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lakehouse snapshots committed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    append_success_style: Style = Style.default.withFg(.green),
    compact_info_style: Style = Style.default.withFg(.cyan),
    overwrite_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    delete_danger_style: Style = Style.default.withFg(.red),
    head_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalAddedFiles(self: LakehouseSnapshots) u32;

    pub fn takeTimeTravel(self: *LakehouseSnapshots) ?usize;

    pub fn handleKey(self: *LakehouseSnapshots, key: Key) bool;

    pub fn handleMouse(self: *LakehouseSnapshots, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LakehouseSnapshots, area: Rect, buf: *Buffer) void;
};

pub const SnapshotOpKind = enum {
    append,
    overwrite,
    compact_replace,
    delete_rows,
};

pub const LakehouseSnapshotRow = struct {
    snapshot_id: []const u8,
    op: SnapshotOpKind = .append,
    added_files: u16 = 12,
    delta_rows_label: []const u8 = "+84k",
    age_label: []const u8 = "14m",
    is_current_head: bool = false,
};
```
