# MaskingRulesList

`MaskingRulesList`: dynamic data-masking and row-level-security (RLS)
policies table showing masking strategy, exempt role, and masked sample output.

![MaskingRulesList](../screenshots/masking_rules_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMaskingRulesList(s: *Stage) !void {
    try s.widget(zui.db.MaskingRulesList{
        .title = "Masking & RLS Policies",
        .policies = &.{
            .{ .target_column = "guests.card_last4", .strategy = .partial_mask, .exempt_role = "billing_bot", .masked_preview = "****-4821", .enforced = true },
            .{ .target_column = "guests.email_addr", .strategy = .salted_hash, .exempt_role = "crm_sync", .masked_preview = "9a4f..e1c", .enforced = true },
            .{ .target_column = "orders.bistro_id", .strategy = .rls_predicate, .exempt_role = "hq_analyst", .masked_preview = "tenant=cur", .enforced = false },
        },
    });
}
```

## Reference

From [`src/widget/masking_rules_list.zig`](../../src/widget/masking_rules_list.zig).

```zig
pub const MaskingRulesList = struct {
    title: []const u8 = "Masking & RLS Policies",
    policies: []const MaskingPolicyRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_previews: bool = true,
    show_exempt_roles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No masking or RLS policies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    enforced_success_style: Style = Style.default.withFg(.green).withBold(),
    bypassed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    preview_accent_style: Style = Style.default.withFg(.magenta),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn strategyTag(s: MaskingStrategyKind) []const u8;

    pub fn bypassedCount(self: MaskingRulesList) usize;

    pub fn takeToggle(self: *MaskingRulesList) ?usize;

    pub fn handleKey(self: *MaskingRulesList, key: Key) bool;

    pub fn handleMouse(self: *MaskingRulesList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MaskingRulesList, area: Rect, buf: *Buffer) void;
};

pub const MaskingStrategyKind = enum {
    redact_full,
    partial_mask,
    salted_hash,
    rls_predicate,
};

pub const MaskingPolicyRow = struct {
    target_column: []const u8,
    strategy: MaskingStrategyKind = .partial_mask,
    exempt_role: []const u8 = "sec_auditor",
    masked_preview: []const u8 = "***",
    enforced: bool = true,
};
```
