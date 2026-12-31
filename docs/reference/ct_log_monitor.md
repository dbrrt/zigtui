# CtLogMonitor

`CtLogMonitor`: Certificate Transparency (`RFC 6962`) watch table flagging
newly logged certificates against expected CA issuers for monitored domains.

![CtLogMonitor](../screenshots/ct_log_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCtLogMonitor(s: *Stage) !void {
    try s.widget(zui.net.CtLogMonitor{
        .watch_title = "CT Watch: *.bistro.paris",
        .entries = &.{
            .{ .domain_san = "pos.bistro.paris", .issuer_ca = "LE-E5", .ct_log_shard = "Argon26", .age_label = "4m", .unexpected_ca = false },
            .{ .domain_san = "menu.bistro.paris", .issuer_ca = "LE-E5", .ct_log_shard = "Xenon26", .age_label = "2h", .unexpected_ca = false },
            .{ .domain_san = "pay.bistro.paris", .issuer_ca = "ZeroSSL", .ct_log_shard = "Nimbus26", .age_label = "1m", .unexpected_ca = true },
        },
    });
}
```

## Reference

From [`src/widget/ct_log_monitor.zig`](../../src/widget/ct_log_monitor.zig).

```zig
pub const CtLogMonitor = struct {
    watch_title: []const u8 = "CT Watch: *.bistro.paris",
    entries: []const CtLogEntryRow = &.{},
    selected: usize = 0,
    alert_ack_requested: ?usize = null,
    show_shards: bool = true,
    show_issuers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CT log certificates matched",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    expected_success_style: Style = Style.default.withFg(.green),
    rogue_danger_style: Style = Style.default.withFg(.red).withBold(),
    issuer_info_style: Style = Style.default.withFg(.cyan),
    shard_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unexpectedIssuerCount(self: CtLogMonitor) usize;

    pub fn takeAlertAck(self: *CtLogMonitor) ?usize;

    pub fn handleKey(self: *CtLogMonitor, key: Key) bool;

    pub fn handleMouse(self: *CtLogMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CtLogMonitor, area: Rect, buf: *Buffer) void;
};

pub const CtLogEntryRow = struct {
    domain_san: []const u8,
    issuer_ca: []const u8 = "Let's Encrypt E5",
    ct_log_shard: []const u8 = "Argon2026h1",
    age_label: []const u8 = "4m",
    unexpected_ca: bool = false,
};
```
