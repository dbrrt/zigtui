# IamPolicyView

`IamPolicyView`: IAM policy statement inspector highlighting `Allow`/`Deny`,
wildcard `*` over-privilege warnings, principals, and condition keys.

![IamPolicyView](../screenshots/iam_policy_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIamPolicyView(s: *Stage) !void {
    try s.widget(zui.ops.IamPolicyView{
        .policy_name = "IAM: role/order-api",
        .statements = &.{
            .{ .sid = "MenuBucketRead", .effect = .allow, .action_pattern = "s3:Get*", .resource_pattern = "s3:menu/*", .condition_key = "Vpc" },
            .{ .sid = "LegacyKmsWild", .effect = .allow, .action_pattern = "kms:*", .resource_pattern = "*" },
            .{ .sid = "DenyPublicAcl", .effect = .deny, .action_pattern = "s3:PutAcl", .resource_pattern = "s3:*", .condition_key = "Pub" },
            .{ .sid = "OrderQueuePub", .effect = .allow, .action_pattern = "sqs:Send", .resource_pattern = "sqs:kds" },
        },
    });
}
```

## Reference

From [`src/widget/iam_policy_view.zig`](../../src/widget/iam_policy_view.zig).

```zig
pub const IamPolicyView = struct {
    policy_name: []const u8 = "IAM: role/bistro-order-api",
    statements: []const IamStatementRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_conditions: bool = true,
    show_wildcard_alerts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IAM policy statements",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    wildcard_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    action_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isWildcardRisk(st: IamStatementRow) bool;

    pub fn wildcardRiskCount(self: IamPolicyView) usize;

    pub fn takeOpen(self: *IamPolicyView) ?usize;

    pub fn handleKey(self: *IamPolicyView, key: Key) bool;

    pub fn handleMouse(self: *IamPolicyView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IamPolicyView, area: Rect, buf: *Buffer) void;
};

pub const IamEffect = enum {
    allow,
    deny,
};

pub const IamStatementRow = struct {
    sid: []const u8,
    effect: IamEffect = .allow,
    action_pattern: []const u8,
    resource_pattern: []const u8 = "*",
    condition_key: []const u8 = "",
};
```
