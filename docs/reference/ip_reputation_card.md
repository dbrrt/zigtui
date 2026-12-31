# IpReputationCard

`IpReputationCard`: source IP threat-intel enrichment card displaying ASN,
GeoIP country, reverse PTR, composite abuse score `0..100`, and blocklist feeds.

![IpReputationCard](../screenshots/ip_reputation_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIpReputationCard(s: *Stage) !void {
    try s.widget(zui.net.IpReputationCard{
        .ip_address = "185.220.101.4",
        .asn_and_geo = "AS205100 DE",
        .ptr_record = "exit4.relay.net",
        .abuse_score = 91,
        .feeds = &.{
            .{ .feed_name = "Spamhaus DROP", .category_label = "botnet", .confidence_pct = 98, .listed = true },
            .{ .feed_name = "CrowdSec Bistro", .category_label = "ssh-bf", .confidence_pct = 94, .listed = true },
            .{ .feed_name = "GreyNoise RIOT", .category_label = "benign", .confidence_pct = 100, .listed = false },
        },
    });
}
```

## Reference

From [`src/widget/ip_reputation_card.zig`](../../src/widget/ip_reputation_card.zig).

```zig
pub const IpReputationCard = struct {
    ip_address: []const u8 = "185.220.101.42",
    asn_and_geo: []const u8 = "AS205100 DE",
    ptr_record: []const u8 = "tor-exit-42.relay.net",
    abuse_score: u8 = 88,
    feeds: []const IpFeedHitRow = &.{},
    selected: usize = 0,
    block_requested: ?usize = null,
    show_ptr: bool = true,
    show_confidence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No threat-intel feeds queried",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    suspect_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    malicious_danger_style: Style = Style.default.withFg(.red).withBold(),
    geo_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn listedFeedCount(self: IpReputationCard) usize;

    pub fn takeBlockRequest(self: *IpReputationCard) ?usize;

    pub fn handleKey(self: *IpReputationCard, key: Key) bool;

    pub fn handleMouse(self: *IpReputationCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IpReputationCard, area: Rect, buf: *Buffer) void;
};

pub const IpFeedHitRow = struct {
    feed_name: []const u8,
    category_label: []const u8 = "scanner",
    confidence_pct: u8 = 90,
    listed: bool = true,
};
```
