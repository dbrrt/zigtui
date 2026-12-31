# WafEventsList

`WafEventsList`: Web-Application Firewall block/challenge stream grouping
OWASP CRS rule ID, client ASN, matched attack payload, and enforcement action.

![WafEventsList](../screenshots/waf_events_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWafEventsList(s: *Stage) !void {
    try s.widget(zui.net.WafEventsList{
        .policy_title = "WAF CRS 4.0: bistro.paris",
        .events = &.{
            .{ .owasp_rule_id = "942100", .client_asn = "AS4134", .matched_snippet = "' OR 1=1-- in /v2/reservations", .action = .blocked_403 },
            .{ .owasp_rule_id = "932130", .client_asn = "AS9009", .matched_snippet = "$(curl evil) in note", .action = .blocked_403 },
            .{ .owasp_rule_id = "913100", .client_asn = "AS16509", .matched_snippet = "headless menu scraper", .action = .js_challenge },
        },
    });
}
```

## Reference

From [`src/widget/waf_events_list.zig`](../../src/widget/waf_events_list.zig).

```zig
pub const WafEventsList = struct {
    policy_title: []const u8 = "WAF CRS 4.0: bistro.paris",
    events: []const WafEventRow = &.{},
    selected: usize = 0,
    rule_tune_requested: ?usize = null,
    show_asn: bool = true,
    show_rule_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No WAF enforcement events",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    challenge_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    log_info_style: Style = Style.default.withFg(.cyan),
    clean_success_style: Style = Style.default.withFg(.green),
    rule_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn actionBadge(act: WafActionKind) []const u8;

    pub fn blockedCount(self: WafEventsList) usize;

    pub fn takeRuleTune(self: *WafEventsList) ?usize;

    pub fn handleKey(self: *WafEventsList, key: Key) bool;

    pub fn handleMouse(self: *WafEventsList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WafEventsList, area: Rect, buf: *Buffer) void;
};

pub const WafActionKind = enum {
    blocked_403,
    js_challenge,
    rate_limited,
    logged_only,
};

pub const WafEventRow = struct {
    owasp_rule_id: []const u8,
    client_asn: []const u8 = "AS13335",
    matched_snippet: []const u8,
    action: WafActionKind = .blocked_403,
};
```
