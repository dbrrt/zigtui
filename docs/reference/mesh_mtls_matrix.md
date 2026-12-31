# MeshMtlsMatrix

`MeshMtlsMatrix`: service-to-service mTLS identity matrix verifying SPIFFE
principal pairs, ALPN wire protocol, X.509 SVID TTL, and RBAC policy verdict.

![MeshMtlsMatrix](../screenshots/mesh_mtls_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMeshMtlsMatrix(s: *Stage) !void {
    try s.widget(zui.net.MeshMtlsMatrix{
        .mesh_title = "SPIFFE mTLS: bistro.mesh",
        .edges = &.{
            .{ .caller_spiffe = "pos-gw", .callee_spiffe = "orders", .wire_proto = "h2/mTLS", .cert_ttl_label = "18h", .verdict = .strict_mtls },
            .{ .caller_spiffe = "orders", .callee_spiffe = "sommelier", .wire_proto = "gRPC/mTLS", .cert_ttl_label = "14h", .verdict = .strict_mtls },
            .{ .caller_spiffe = "kiosk-ui", .callee_spiffe = "cellar-db", .wire_proto = "h2c", .cert_ttl_label = "0h", .verdict = .denied_rbac },
        },
    });
}
```

## Reference

From [`src/widget/mesh_mtls_matrix.zig`](../../src/widget/mesh_mtls_matrix.zig).

```zig
pub const MeshMtlsMatrix = struct {
    mesh_title: []const u8 = "SPIFFE mTLS Mesh: bistro.ns",
    edges: []const SpiffeEdgeRow = &.{},
    selected: usize = 0,
    audit_requested: ?usize = null,
    show_proto: bool = true,
    show_cert_ttl: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SPIFFE mTLS peer edges",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    strict_success_style: Style = Style.default.withFg(.green).withBold(),
    permissive_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    denied_danger_style: Style = Style.default.withFg(.red).withBold(),
    proto_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: MtlsPolicyVerdict) []const u8;

    pub fn nonStrictCount(self: MeshMtlsMatrix) usize;

    pub fn takeAudit(self: *MeshMtlsMatrix) ?usize;

    pub fn handleKey(self: *MeshMtlsMatrix, key: Key) bool;

    pub fn handleMouse(self: *MeshMtlsMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MeshMtlsMatrix, area: Rect, buf: *Buffer) void;
};

pub const MtlsPolicyVerdict = enum {
    strict_mtls,
    permissive_plaintext,
    denied_rbac,
};

pub const SpiffeEdgeRow = struct {
    caller_spiffe: []const u8,
    callee_spiffe: []const u8,
    wire_proto: []const u8 = "h2/mTLS",
    cert_ttl_label: []const u8 = "19h",
    verdict: MtlsPolicyVerdict = .strict_mtls,
};
```
