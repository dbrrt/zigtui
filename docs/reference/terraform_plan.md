# TerraformPlan

`TerraformPlan`: infrastructure change plan grouping resources into create,
update, replace, and destroy actions with summary counts.

![TerraformPlan](../screenshots/terraform_plan.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTerraformPlan(s: *Stage) !void {
    try s.widget(zui.ops.TerraformPlan{
        .selected = 0,
        .resources = &.{
            .{ .action = .create, .resource_type = "aws_rds", .name = "orders_read", .detail = "db.r7g.large" },
            .{ .action = .update, .resource_type = "k8s_deploy", .name = "pos_api", .detail = "3 → 6 pods" },
            .{ .action = .replace, .resource_type = "aws_cache", .name = "menu_kv", .detail = "engine 7.2" },
            .{ .action = .destroy, .resource_type = "aws_sqs", .name = "fax_orders", .detail = "retired" },
        },
    });
}
```

## Reference

From [`src/widget/terraform_plan.zig`](../../src/widget/terraform_plan.zig).

```zig
pub const TerraformPlan = struct {
    resources: []const PlannedResource = &.{},
    show_summary: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No infrastructure changes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    accent_style: Style = Style.default.withFg(.magenta).withBold(),
    removed_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Resource index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TerraformPlan) ?usize;

    pub fn handleKey(self: *TerraformPlan, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TerraformPlan, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TerraformPlan, area: Rect, buf: *Buffer) void;
};

pub const PlanAction = enum { create, update, replace, destroy };

pub const PlannedResource = struct {
    action: PlanAction = .update,
    resource_type: []const u8 = "",
    name: []const u8,
    detail: []const u8 = "",
};
```
