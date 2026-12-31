# KeyringBrowser

`KeyringBrowser`: SSH, OpenPGP, and `age` cryptographic keys inventory showing
algorithm (`Ed25519`/`RSA4096`), fingerprint suffix, expiry label, and trust tier.

![KeyringBrowser](../screenshots/keyring_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyringBrowser(s: *Stage) !void {
    try s.widget(zui.net.KeyringBrowser{
        .vault_title = "Keyring: gnupg + ssh-agent",
        .keys = &.{
            .{ .identity_label = "chef@bistro.paris", .algo_tag = "Ed25519", .fingerprint_short = "9F4A12", .expiry_label = "2027-09", .trust = .ultimate_trust },
            .{ .identity_label = "cellar-backup.age", .algo_tag = "X25519", .fingerprint_short = "7B22D0", .expiry_label = "2028-01", .trust = .marginal_trust },
            .{ .identity_label = "pos-deploy-2023", .algo_tag = "RSA4096", .fingerprint_short = "C01E88", .expiry_label = "2024-01", .trust = .expired_or_revoked },
        },
    });
}
```

## Reference

From [`src/widget/keyring_browser.zig`](../../src/widget/keyring_browser.zig).

```zig
pub const KeyringBrowser = struct {
    vault_title: []const u8 = "Keyring: ~/.gnupg + ssh-agent",
    keys: []const KeyringItemRow = &.{},
    selected: usize = 0,
    export_requested: ?usize = null,
    show_fingerprints: bool = true,
    show_expiry: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cryptographic keys in keyring",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ultimate_success_style: Style = Style.default.withFg(.green).withBold(),
    marginal_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    revoked_danger_style: Style = Style.default.withFg(.red).withBold(),
    algo_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn trustBadge(tr: KeyTrustLevel) []const u8;

    pub fn invalidKeyCount(self: KeyringBrowser) usize;

    pub fn takeExport(self: *KeyringBrowser) ?usize;

    pub fn handleKey(self: *KeyringBrowser, key: Key) bool;

    pub fn handleMouse(self: *KeyringBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KeyringBrowser, area: Rect, buf: *Buffer) void;
};

pub const KeyTrustLevel = enum {
    ultimate_trust,
    marginal_trust,
    expired_or_revoked,
};

pub const KeyringItemRow = struct {
    identity_label: []const u8,
    algo_tag: []const u8 = "Ed25519",
    fingerprint_short: []const u8,
    expiry_label: []const u8 = "2027-04",
    trust: KeyTrustLevel = .ultimate_trust,
};
```
