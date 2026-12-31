# SbomBrowser

`SbomBrowser`: software bill-of-materials (`SPDX`/`CycloneDX`) component
tree with PURL, supplier, and cryptographic hash columns.

![SbomBrowser](../screenshots/sbom_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSbomBrowser(s: *Stage) !void {
    try s.widget(zui.git.SbomBrowser{
        .title = "SBOM Components",
        .format = .cyclonedx,
        .spec_version = "1.6",
        .components = &.{
            .{ .purl = "pkg:zig/bistro@1.4.0", .supplier = "bistro", .sha256 = "a8c412f", .depth = 0 },
            .{ .purl = "pkg:zig/zspice@0.9.2", .supplier = "cellar", .sha256 = "e91b03d", .depth = 1 },
            .{ .purl = "pkg:zig/zbroth@0.4.1", .supplier = "pantry", .sha256 = "7c40f9a", .depth = 1 },
            .{ .purl = "pkg:zig/zsaffron@0.2.0", .supplier = "spiceco", .sha256 = "3d85e1b", .depth = 2 },
        },
    });
}
```

## Reference

From [`src/widget/sbom_browser.zig`](../../src/widget/sbom_browser.zig).

```zig
pub const SbomBrowser = struct {
    title: []const u8 = "SBOM Components",
    format: SbomFormat = .cyclonedx,
    spec_version: []const u8 = "1.6",
    components: []const SbomComponent = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_hashes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SBOM components indexed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    spec_success_style: Style = Style.default.withFg(.green).withBold(),
    supplier_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    hash_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatLabel(f: SbomFormat) []const u8;

    pub fn takeInspect(self: *SbomBrowser) ?usize;

    pub fn handleKey(self: *SbomBrowser, key: Key) bool;

    pub fn handleMouse(self: *SbomBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SbomBrowser, area: Rect, buf: *Buffer) void;
};

pub const SbomFormat = enum {
    cyclonedx,
    spdx,
};

pub const SbomComponent = struct {
    purl: []const u8,
    supplier: []const u8 = "",
    sha256: []const u8 = "",
    depth: u8 = 0,
};
```
