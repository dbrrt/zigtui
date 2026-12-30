# CertificateCard

`CertificateCard`: a TLS certificate's validity, trust chain, covered host
names, and a button to renew it.

![CertificateCard](../screenshots/certificate_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCertificateCard(s: *Stage) !void {
    try s.widget(zui.net.CertificateCard{
        .host = " kitchen.example ",
        .status = .expiring,
        .days_left = 11,
        .chain = &.{ "ISRG Root X1", "R11", "kitchen.example" },
        .sans = &.{ "kitchen.example", "menu.kitchen.example" },
        .protocol = "TLS 1.3 · ECDSA P-256",
        .focused = true,
    });
}
```

## Reference

From [`src/widget/certificate_card.zig`](../../src/widget/certificate_card.zig).

```zig
pub const CertificateCard = struct {
    host: []const u8 = "",
    status: enum { valid, expiring, expired, revoked } = .valid,
    /// Negative once past the end date.
    days_left: i32 = 90,
    /// From root to leaf.
    chain: []const []const u8 = &.{},
    /// Subject alternative names.
    sans: []const []const u8 = &.{},
    protocol: []const u8 = "",
    renewed: bool = false,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether the user asked to renew the certificate, once.
    pub fn takeRenewed(self: *CertificateCard) bool;

    /// `r` or Enter asks to renew the certificate.
    pub fn handleKey(self: *CertificateCard, key: Key) bool;

    /// Clicking `[r Renew]` asks to renew the certificate.
    pub fn handleMouse(self: *CertificateCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CertificateCard, area: Rect, buf: *Buffer) void;
};
```
