# TlsHandshake

`TlsHandshake`: stepwise TLS negotiation view displaying protocol version,
cipher suite, ALPN choice, certificate chain expiry, and phase timings.

![TlsHandshake](../screenshots/tls_handshake.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTlsHandshake(s: *Stage) !void {
    try s.widget(zui.net.TlsHandshake{
        .host = "pay.pos-tokyo.jp",
        .version = "TLS 1.3",
        .cipher = "AES_256_GCM",
        .alpn = "h2",
        .cert_chain = "ISRG Root X1 › R11 › *.pos-tokyo.jp",
        .cert_days_left = 73,
        .selected = 1,
        .steps = &.{
            .{ .phase = "ClientHello", .detail = "SNI pay.pos-tokyo.jp", .offset_ms = 0 },
            .{ .phase = "ServerHello", .detail = "x25519 + PSK", .offset_ms = 6 },
            .{ .phase = "CertificateVerify", .detail = "ECDSA-P256 ok", .offset_ms = 11 },
            .{ .phase = "Finished", .detail = "1-RTT session", .offset_ms = 14 },
        },
    });
}
```

## Reference

From [`src/widget/tls_handshake.zig`](../../src/widget/tls_handshake.zig).

```zig
pub const TlsHandshake = struct {
    host: []const u8 = "",
    version: []const u8 = "TLS 1.3",
    cipher: []const u8 = "TLS_AES_256_GCM_SHA384",
    alpn: []const u8 = "h2",
    cert_chain: []const u8 = "",
    cert_days_left: i32 = 90,
    verified: bool = true,
    steps: []const HandshakeStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No handshake steps",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    proto_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Step index picked with Enter or double-click, once.
    pub fn takePicked(self: *TlsHandshake) ?usize;

    pub fn handleKey(self: *TlsHandshake, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TlsHandshake, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TlsHandshake, area: Rect, buf: *Buffer) void;
};

pub const HandshakeStepState = enum { done, active, failed, pending };

pub const HandshakeStep = struct {
    phase: []const u8,
    detail: []const u8 = "",
    offset_ms: u32 = 0,
    state: HandshakeStepState = .done,
};
```
