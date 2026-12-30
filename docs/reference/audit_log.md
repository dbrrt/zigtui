# AuditLog

`AuditLog`: security and administrative audit trail with outcome marker,
actor, action, target resource, and age.

![AuditLog](../screenshots/audit_log.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAuditLog(s: *Stage) !void {
    try s.widget(zui.ops.AuditLog{
        .selected = 0,
        .entries = &.{
            .{ .actor = "ken", .action = "secret.rotate", .target = "pos/stripe-key", .outcome = .elevated, .age_ms = 45_000 },
            .{ .actor = "mio", .action = "menu.publish", .target = "winter-2026", .outcome = .allowed, .age_ms = 600_000 },
            .{ .actor = "guest", .action = "refund.issue", .target = "order/9182", .outcome = .denied, .age_ms = 1_800_000 },
            .{ .actor = "cron", .action = "backup.verify", .target = "orders-db", .outcome = .allowed, .age_ms = 7_200_000 },
        },
    });
}
```

## Reference

From [`src/widget/audit_log.zig`](../../src/widget/audit_log.zig).

```zig
pub const AuditLog = struct {
    entries: []const AuditEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No audit events",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    actor_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Event the user asked to inspect, once.
    pub fn takePicked(self: *AuditLog) ?usize;

    pub fn handleKey(self: *AuditLog, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *AuditLog, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AuditLog, area: Rect, buf: *Buffer) void;
};

pub const AuditEntry = struct {
    actor: []const u8,
    action: []const u8,
    target: []const u8 = "",
    outcome: enum { allowed, elevated, denied } = .allowed,
    age_ms: u64 = 0,
};
```
