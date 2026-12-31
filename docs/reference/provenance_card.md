# ProvenanceCard

`ProvenanceCard`: SLSA build attestation inspector verifying builder ID,
source repository URI, commit digest, and reproducibility flag.

![ProvenanceCard](../screenshots/provenance_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProvenanceCard(s: *Stage) !void {
    try s.widget(zui.git.ProvenanceCard{
        .artifact_name = "bistro-1.4.tar.gz",
        .slsa_level = .slsa_3,
        .builder_id = "ci.bistro.dev/hermetic-v2",
        .source_uri = "git+https://bistro.dev/core@v1.4.0",
        .commit_digest = "sha256:94e0c81b3a72f5d1e6a04c92",
        .reproducible = true,
        .verified = true,
    });
}
```

## Reference

From [`src/widget/provenance_card.zig`](../../src/widget/provenance_card.zig).

```zig
pub const ProvenanceCard = struct {
    artifact_name: []const u8 = "app.tar.gz",
    slsa_level: SlsaLevel = .slsa_3,
    builder_id: []const u8 = "https://github.com/actions/runner",
    source_uri: []const u8 = "git+https://example.com/repo",
    commit_digest: []const u8 = "sha1:0000000",
    reproducible: bool = true,
    verified: bool = true,
    verify_requested: bool = false,
    show_digest: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    verified_success_style: Style = Style.default.withFg(.green).withBold(),
    unverified_danger_style: Style = Style.default.withFg(.red).withBold(),
    repro_info_style: Style = Style.default.withFg(.cyan),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    level_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn levelBadge(lvl: SlsaLevel) []const u8;

    pub fn takeVerify(self: *ProvenanceCard) bool;

    pub fn handleKey(self: *ProvenanceCard, key: Key) bool;

    pub fn handleMouse(self: *ProvenanceCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProvenanceCard, area: Rect, buf: *Buffer) void;
};

pub const SlsaLevel = enum {
    slsa_0,
    slsa_1,
    slsa_2,
    slsa_3,
    slsa_4,
};
```
