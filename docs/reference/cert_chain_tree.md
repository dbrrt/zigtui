# CertChainTree

`CertChainTree`: Root -> Intermediate -> Leaf X.509 trust tree verifying
remaining validity days, SAN summary, key algorithm, and OCSP/CRL status.

![CertChainTree](../screenshots/cert_chain_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCertChainTree(s: *Stage) !void {
    try s.widget(zui.net.CertChainTree{
        .peer_title = "X.509: pos.bistro.paris:443",
        .nodes = &.{
            .{ .depth = 0, .subject_cn = "ISRG Root X1", .san_or_usage = "CA", .days_remaining = 3340, .ocsp = .ocsp_good },
            .{ .depth = 1, .subject_cn = "Let's Encrypt E5", .san_or_usage = "IntCA", .days_remaining = 710, .ocsp = .ocsp_good },
            .{ .depth = 2, .subject_cn = "pos.bistro.paris", .san_or_usage = "SAN:3", .days_remaining = 11, .ocsp = .ocsp_staple_stale },
        },
    });
}
```

## Reference

From [`src/widget/cert_chain_tree.zig`](../../src/widget/cert_chain_tree.zig).

```zig
pub const CertChainTree = struct {
    peer_title: []const u8 = "X.509 Chain: pos.bistro.paris:443",
    nodes: []const CertChainNodeRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_ocsp: bool = true,
    show_san: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No X.509 certificate chain",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green).withBold(),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    san_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ocspTag(st: OcspRevokeStatus) []const u8;

    pub fn unhealthyCertCount(self: CertChainTree) usize;

    pub fn takeInspect(self: *CertChainTree) ?usize;

    pub fn handleKey(self: *CertChainTree, key: Key) bool;

    pub fn handleMouse(self: *CertChainTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CertChainTree, area: Rect, buf: *Buffer) void;
};

pub const OcspRevokeStatus = enum {
    ocsp_good,
    ocsp_staple_stale,
    revoked_or_expired,
};

pub const CertChainNodeRow = struct {
    depth: u8 = 0,
    subject_cn: []const u8,
    san_or_usage: []const u8 = "CA:TRUE",
    days_remaining: i32 = 90,
    ocsp: OcspRevokeStatus = .ocsp_good,
};
```
