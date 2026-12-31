# DriftReportList

`DriftReportList`: out-of-band cloud resource mutations table diffing
declared IaC attributes against live provider state.

![DriftReportList](../screenshots/drift_report_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDriftReportList(s: *Stage) !void {
    try s.widget(zui.ops.DriftReportList{
        .report_title = "IaC Drift: bistro-aws",
        .drifts = &.{
            .{ .resource_addr = "aws_sg.kitchen_api", .attribute_name = "cidr", .declared_val = "10.0/16", .live_val = "0.0/0", .kind = .modified },
            .{ .resource_addr = "aws_s3.menu_snaps", .attribute_name = "bucket", .declared_val = "present", .live_val = "absent", .kind = .deleted_live },
            .{ .resource_addr = "aws_rds.pg_recipes", .attribute_name = "iops", .declared_val = "6000", .live_val = "12000", .kind = .modified },
            .{ .resource_addr = "aws_iam.temp_chef", .attribute_name = "role", .declared_val = "none", .live_val = "manual", .kind = .unmanaged },
        },
    });
}
```

## Reference

From [`src/widget/drift_report_list.zig`](../../src/widget/drift_report_list.zig).

```zig
pub const DriftReportList = struct {
    report_title: []const u8 = "IaC Drift Report",
    drifts: []const ResourceDriftRow = &.{},
    selected: usize = 0,
    reconcile_requested: ?usize = null,
    show_attributes: bool = true,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cloud state drift detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    mod_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deleted_danger_style: Style = Style.default.withFg(.red).withBold(),
    addr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn destructiveDriftCount(self: DriftReportList) usize;

    pub fn takeReconcile(self: *DriftReportList) ?usize;

    pub fn handleKey(self: *DriftReportList, key: Key) bool;

    pub fn handleMouse(self: *DriftReportList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DriftReportList, area: Rect, buf: *Buffer) void;
};

pub const DriftKind = enum {
    modified,
    deleted_live,
    unmanaged,
};

pub const ResourceDriftRow = struct {
    resource_addr: []const u8,
    attribute_name: []const u8,
    declared_val: []const u8,
    live_val: []const u8,
    kind: DriftKind = .modified,
};
```
