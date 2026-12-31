# TagComplianceTable

`TagComplianceTable`: cloud resource tagging audit (`owner`, `cost-center`,
`env`) scoring coverage `%` and untagged count by account and service.

![TagComplianceTable](../screenshots/tag_compliance_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTagComplianceTable(s: *Stage) !void {
    try s.widget(zui.ops.TagComplianceTable{
        .title = "Tag Audit: bistro-org",
        .min_coverage_pct = 90,
        .scopes = &.{
            .{ .scope_name = "prod-eu / eks", .missing_tag_hint = "owner", .coverage_pct = 98, .untagged_count = 2 },
            .{ .scope_name = "sandbox / ec2", .missing_tag_hint = "cost-ctr", .coverage_pct = 67, .untagged_count = 24 },
            .{ .scope_name = "data-lake / s3", .missing_tag_hint = "retention", .coverage_pct = 84, .untagged_count = 9 },
            .{ .scope_name = "prod-us / rds", .missing_tag_hint = "env", .coverage_pct = 95, .untagged_count = 1 },
        },
    });
}
```

## Reference

From [`src/widget/tag_compliance_table.zig`](../../src/widget/tag_compliance_table.zig).

```zig
pub const TagComplianceTable = struct {
    title: []const u8 = "Tag Compliance (owner/cc/env)",
    min_coverage_pct: u8 = 90,
    scopes: []const TagAuditRow = &.{},
    selected: usize = 0,
    remediate_requested: ?usize = null,
    show_missing_tags: bool = true,
    show_untagged_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No accounts in tag audit",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compliant_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    breach_danger_style: Style = Style.default.withFg(.red).withBold(),
    tag_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nonCompliantCount(self: TagComplianceTable) usize;

    pub fn takeRemediate(self: *TagComplianceTable) ?usize;

    pub fn handleKey(self: *TagComplianceTable, key: Key) bool;

    pub fn handleMouse(self: *TagComplianceTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TagComplianceTable, area: Rect, buf: *Buffer) void;
};

pub const TagAuditRow = struct {
    scope_name: []const u8,
    missing_tag_hint: []const u8 = "cost-center",
    coverage_pct: u8 = 94,
    untagged_count: u16 = 3,
};
```
