# IdsAlertStream

`IdsAlertStream`: Suricata/Zeek-style network intrusion alerts showing
severity tier, 5-tuple flow summary, signature category, and PCAP jump action.

![IdsAlertStream](../screenshots/ids_alert_stream.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIdsAlertStream(s: *Stage) !void {
    try s.widget(zui.net.IdsAlertStream{
        .sensor_title = "IDS Sensor: tap0 (Suricata 7)",
        .alerts = &.{
            .{ .severity = .critical_p1, .signature_title = "SSH Credential Stuffing", .flow_tuple = "185.220.101.4->:22", .category_tag = "AUTH", .pcap_offset_kb = 128 },
            .{ .severity = .medium_p2, .signature_title = "PostgreSQL Port Probe", .flow_tuple = "45.148.10.22->:5432", .category_tag = "RECON", .pcap_offset_kb = 384 },
            .{ .severity = .notice_p3, .signature_title = "Legacy TLS 1.1 Handshake", .flow_tuple = "10.44.2.9->:443", .category_tag = "POLICY", .pcap_offset_kb = 512 },
        },
    });
}
```

## Reference

From [`src/widget/ids_alert_stream.zig`](../../src/widget/ids_alert_stream.zig).

```zig
pub const IdsAlertStream = struct {
    sensor_title: []const u8 = "IDS Sensor: tap0 (Suricata 7)",
    alerts: []const IdsAlertRow = &.{},
    selected: usize = 0,
    pcap_jump_requested: ?usize = null,
    show_flows: bool = true,
    show_categories: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IDS signature alerts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    p1_danger_style: Style = Style.default.withFg(.red).withBold(),
    p2_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    p3_info_style: Style = Style.default.withFg(.cyan),
    quiet_success_style: Style = Style.default.withFg(.green),
    cat_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(sev: IdsSeverity) []const u8;

    pub fn criticalCount(self: IdsAlertStream) usize;

    pub fn takePcapJump(self: *IdsAlertStream) ?usize;

    pub fn handleKey(self: *IdsAlertStream, key: Key) bool;

    pub fn handleMouse(self: *IdsAlertStream, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IdsAlertStream, area: Rect, buf: *Buffer) void;
};

pub const IdsSeverity = enum {
    critical_p1,
    medium_p2,
    notice_p3,
};

pub const IdsAlertRow = struct {
    severity: IdsSeverity = .medium_p2,
    signature_title: []const u8,
    flow_tuple: []const u8,
    category_tag: []const u8 = "ET-EXPLOIT",
    pcap_offset_kb: u32 = 0,
};
```
