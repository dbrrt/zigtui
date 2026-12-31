# OauthFlowView

`OauthFlowView`: step-by-step OAuth 2.1 / OIDC PKCE handshake debugger
tracing `/authorize`, PKCE `S256` challenge, `/token` exchange, and JWT claims.

![OauthFlowView](../screenshots/oauth_flow_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOauthFlowView(s: *Stage) !void {
    try s.widget(zui.net.OauthFlowView{
        .flow_title = "OIDC PKCE (S256): staff-sso",
        .granted_scopes = "openid pos:shift",
        .steps = &.{
            .{ .step_name = "GET /authorize", .claim_or_param = "pkce=S256", .latency_ms = 14, .status = .verified_ok },
            .{ .step_name = "POST /token", .claim_or_param = "alg=EdDSA", .latency_ms = 22, .status = .verified_ok },
            .{ .step_name = "GET /userinfo", .claim_or_param = "role=sommelier", .latency_ms = 9, .status = .verified_ok },
        },
    });
}
```

## Reference

From [`src/widget/oauth_flow_view.zig`](../../src/widget/oauth_flow_view.zig).

```zig
pub const OauthFlowView = struct {
    flow_title: []const u8 = "OIDC PKCE (S256): staff-sso",
    granted_scopes: []const u8 = "openid pos:shift cellar:read",
    steps: []const OauthFlowStepRow = &.{},
    selected: usize = 0,
    replay_requested: ?usize = null,
    show_scopes: bool = true,
    show_latencies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OAuth2 / OIDC handshake steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    claim_info_style: Style = Style.default.withFg(.cyan),
    scope_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn statusGlyph(st: OauthStepStatus) []const u8;

    pub fn failedStepCount(self: OauthFlowView) usize;

    pub fn takeReplay(self: *OauthFlowView) ?usize;

    pub fn handleKey(self: *OauthFlowView, key: Key) bool;

    pub fn handleMouse(self: *OauthFlowView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OauthFlowView, area: Rect, buf: *Buffer) void;
};

pub const OauthStepStatus = enum {
    verified_ok,
    in_flight,
    rejected_error,
};

pub const OauthFlowStepRow = struct {
    step_name: []const u8,
    claim_or_param: []const u8,
    latency_ms: u16 = 12,
    status: OauthStepStatus = .verified_ok,
};
```
