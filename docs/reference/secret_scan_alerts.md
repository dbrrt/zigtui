# SecretScanAlerts

`SecretScanAlerts`: leaked-credential findings table showing pattern kind,
commit hash, file line, revocation state, and bypass reason.

![SecretScanAlerts](../screenshots/secret_scan_alerts.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSecretScanAlerts(s: *Stage) !void {
    try s.widget(zui.git.SecretScanAlerts{
        .title = "Secret Scan Alerts",
        .alerts = &.{
            .{ .pattern_kind = "STRIPE-KEY", .commit_hash = "9f1a4c", .location = "pos.zig:42", .state = .active },
            .{ .pattern_kind = "AWS-SECRET", .commit_hash = "7c20e8", .location = "sync.zig:89", .state = .revoked },
            .{ .pattern_kind = "HMAC-TOKEN", .commit_hash = "3b82d1", .location = "test.zig:11", .state = .bypassed, .bypass_reason = "fixture" },
            .{ .pattern_kind = "SMTP-PASS", .commit_hash = "e419b0", .location = "mail.zig:27", .state = .revoked },
        },
    });
}
```

## Reference

From [`src/widget/secret_scan_alerts.zig`](../../src/widget/secret_scan_alerts.zig).

```zig
pub const SecretScanAlerts = struct {
    title: []const u8 = "Secret Scan Alerts",
    alerts: []const SecretAlertRow = &.{},
    selected: usize = 0,
    revoke_requested: ?usize = null,
    show_bypass: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No leaked credentials detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_danger_style: Style = Style.default.withFg(.red).withBold(),
    revoked_success_style: Style = Style.default.withFg(.green).withBold(),
    bypass_warning_style: Style = Style.default.withFg(.yellow),
    commit_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: SecretScanAlerts) usize;

    pub fn takeRevoke(self: *SecretScanAlerts) ?usize;

    pub fn stateBadge(st: SecretRevokeState) []const u8;

    pub fn handleKey(self: *SecretScanAlerts, key: Key) bool;

    pub fn handleMouse(self: *SecretScanAlerts, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SecretScanAlerts, area: Rect, buf: *Buffer) void;
};

pub const SecretRevokeState = enum {
    active,
    revoked,
    bypassed,
};

pub const SecretAlertRow = struct {
    pattern_kind: []const u8,
    commit_hash: []const u8 = "",
    location: []const u8 = "",
    state: SecretRevokeState = .active,
    bypass_reason: []const u8 = "",
};
```
