# CspPolicyView

`CspPolicyView`: Content-Security-Policy directive analyzer highlighting
`'nonce-...'`/`'strict-dynamic'` hardening, `'unsafe-inline'`, and CSP reports.

![CspPolicyView](../screenshots/csp_policy_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCspPolicyView(s: *Stage) !void {
    try s.widget(zui.net.CspPolicyView{
        .header_name = "CSP: menu.bistro.paris",
        .directives = &.{
            .{ .directive_name = "script-src", .sources_expr = "'nonce-9f2a' 'strict-dynamic'", .violation_reports = 0, .risk = .strict_safe },
            .{ .directive_name = "img-src", .sources_expr = "'self' https://cdn.bistro.paris", .violation_reports = 2, .risk = .broad_warning },
            .{ .directive_name = "style-src", .sources_expr = "'self' 'unsafe-inline'", .violation_reports = 17, .risk = .unsafe_high },
        },
    });
}
```

## Reference

From [`src/widget/csp_policy_view.zig`](../../src/widget/csp_policy_view.zig).

```zig
pub const CspPolicyView = struct {
    header_name: []const u8 = "Content-Security-Policy (enforce)",
    directives: []const CspDirectiveRow = &.{},
    selected: usize = 0,
    tighten_requested: ?usize = null,
    show_violations: bool = true,
    show_risk_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CSP directives parsed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green).withBold(),
    broad_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unsafe_danger_style: Style = Style.default.withFg(.red).withBold(),
    dir_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn riskBadge(rk: CspRiskLevel) []const u8;

    pub fn unsafeDirectiveCount(self: CspPolicyView) usize;

    pub fn takeTighten(self: *CspPolicyView) ?usize;

    pub fn handleKey(self: *CspPolicyView, key: Key) bool;

    pub fn handleMouse(self: *CspPolicyView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CspPolicyView, area: Rect, buf: *Buffer) void;
};

pub const CspRiskLevel = enum {
    strict_safe,
    broad_warning,
    unsafe_high,
};

pub const CspDirectiveRow = struct {
    directive_name: []const u8,
    sources_expr: []const u8,
    violation_reports: u32 = 0,
    risk: CspRiskLevel = .strict_safe,
};
```
