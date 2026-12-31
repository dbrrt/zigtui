# DnssecChain

`DnssecChain`: `DNSKEY` -> `DS` -> `RRSIG` chain-of-trust verifier walking
root `.` -> TLD -> authoritative zone records with key tag and algorithm.

![DnssecChain](../screenshots/dnssec_chain.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDnssecChain(s: *Stage) !void {
    try s.widget(zui.net.DnssecChain{
        .qname_title = "DNSSEC AD: pos.bistro.paris.",
        .links = &.{
            .{ .zone_name = ". (root)", .rr_summary = "KSK->ZSK", .algo_label = "RSA256", .key_tag = 20326, .status = .secure_ad },
            .{ .zone_name = "paris.", .rr_summary = "DS->DNSKEY", .algo_label = "RSA256", .key_tag = 51092, .status = .secure_ad },
            .{ .zone_name = "bistro.paris.", .rr_summary = "RRSIG->A", .algo_label = "ECDSA256", .key_tag = 44112, .status = .secure_ad },
        },
    });
}
```

## Reference

From [`src/widget/dnssec_chain.zig`](../../src/widget/dnssec_chain.zig).

```zig
pub const DnssecChain = struct {
    qname_title: []const u8 = "DNSSEC AD Chain: pos.bistro.paris.",
    links: []const DnssecZoneLinkRow = &.{},
    selected: usize = 0,
    reverify_requested: ?usize = null,
    show_key_tags: bool = true,
    show_algos: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DNSSEC delegation links",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    secure_success_style: Style = Style.default.withFg(.green).withBold(),
    insecure_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bogus_danger_style: Style = Style.default.withFg(.red).withBold(),
    rr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn statusBadge(st: DnssecValStatus) []const u8;

    pub fn bogusLinkCount(self: DnssecChain) usize;

    pub fn takeReverify(self: *DnssecChain) ?usize;

    pub fn handleKey(self: *DnssecChain, key: Key) bool;

    pub fn handleMouse(self: *DnssecChain, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DnssecChain, area: Rect, buf: *Buffer) void;
};

pub const DnssecValStatus = enum {
    secure_ad,
    unsigned_insecure,
    bogus_servfail,
};

pub const DnssecZoneLinkRow = struct {
    zone_name: []const u8,
    rr_summary: []const u8 = "DS->DNSKEY",
    algo_label: []const u8 = "ECDSAP256",
    key_tag: u16 = 20326,
    status: DnssecValStatus = .secure_ad,
};
```
