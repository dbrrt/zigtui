# SignatureCard

`SignatureCard`: GPG, SSH, and Sigstore commit/tag verification card
displaying signer identity, key fingerprint, and trust level.

![SignatureCard](../screenshots/signature_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSignatureCard(s: *Stage) !void {
    try s.widget(zui.git.SignatureCard{
        .ref_name = "tag/v1.4.0",
        .scheme = .ssh,
        .trust = .verified,
        .signer = "auguste@bistro.dev",
        .fingerprint = "SHA256:k8Lp9xR4vN2mQ7z9wB5tJ3cH",
        .timestamp = "2026-04-17",
    });
}
```

## Reference

From [`src/widget/signature_card.zig`](../../src/widget/signature_card.zig).

```zig
pub const SignatureCard = struct {
    ref_name: []const u8 = "HEAD",
    scheme: SigScheme = .ssh,
    trust: SigTrustState = .verified,
    signer: []const u8 = "signer@example.com",
    fingerprint: []const u8 = "SHA256:0000",
    timestamp: []const u8 = "",
    verify_requested: bool = false,
    show_fingerprint: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    key_info_style: Style = Style.default.withFg(.cyan),
    scheme_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isTrusted(self: SignatureCard) bool;

    pub fn takeVerify(self: *SignatureCard) bool;

    pub fn schemeLabel(s: SigScheme) []const u8;

    pub fn trustBadge(t: SigTrustState) []const u8;

    pub fn handleKey(self: *SignatureCard, key: Key) bool;

    pub fn handleMouse(self: *SignatureCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SignatureCard, area: Rect, buf: *Buffer) void;
};

pub const SigScheme = enum {
    ssh,
    gpg,
    sigstore,
};

pub const SigTrustState = enum {
    verified,
    unverified_key,
    bad_signature,
    unsigned,
};
```
