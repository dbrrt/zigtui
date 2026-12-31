# PolicyRuleList

`PolicyRuleList`: input/output guardrail rules table displaying stage scope,
enforcement action, cumulative trigger counts, and enable toggle requests.

![PolicyRuleList](../screenshots/policy_rule_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPolicyRuleList(s: *Stage) !void {
    try s.widget(zui.ai.PolicyRuleList{
        .title = "Guardrail Policy Rules",
        .selected = 0,
        .rules = &.{
            .{ .name = "raw_allergen_disclaimer", .stage = "output", .action = .block, .triggers = 18, .enabled = true },
            .{ .name = "guest_card_pan_scrub", .stage = "input", .action = .redact, .triggers = 43, .enabled = true },
            .{ .name = "alcohol_pairing_age_note", .stage = "output", .action = .warn, .triggers = 11, .enabled = true },
            .{ .name = "competitor_price_quote", .stage = "output", .action = .audit, .triggers = 5, .enabled = false },
        },
    });
}
```

## Reference

From [`src/widget/policy_rule_list.zig`](../../src/widget/policy_rule_list.zig).

```zig
pub const PolicyRuleList = struct {
    title: []const u8 = "Guardrail Policy Rules",
    rules: []const PolicyRule = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No guardrail rules configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    stage_accent_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn enabledCount(self: PolicyRuleList) usize;

    pub fn totalTriggers(self: PolicyRuleList) u64;

    pub fn takeToggle(self: *PolicyRuleList) ?usize;

    pub fn actionBadge(a: PolicyAction) []const u8;

    pub fn handleKey(self: *PolicyRuleList, key: Key) bool;

    pub fn handleMouse(self: *PolicyRuleList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PolicyRuleList, area: Rect, buf: *Buffer) void;
};

pub const PolicyAction = enum {
    block,
    redact,
    warn,
    audit,
};

pub const PolicyRule = struct {
    name: []const u8,
    stage: []const u8 = "input",
    action: PolicyAction = .block,
    triggers: u32 = 0,
    enabled: bool = true,
};
```
