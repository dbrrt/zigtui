# LicenseMatrix

`LicenseMatrix`: dependency license inventory (`MIT`, `Apache-2.0`,
`MPL-2.0`, `GPL-3.0`) checking compatibility against workspace policy.

![LicenseMatrix](../screenshots/license_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLicenseMatrix(s: *Stage) !void {
    try s.widget(zui.code.LicenseMatrix{
        .title = "License Policy",
        .policy_name = "permissive",
        .selected = 2,
        .packages = &.{
            .{ .package = "pantry-io", .spdx = "MIT", .verdict = .allowed },
            .{ .package = "saffron-xml", .spdx = "MPL-2.0", .verdict = .review, .copyleft = true },
            .{ .package = "gastro-solver", .spdx = "GPL-3.0-only", .verdict = .denied, .copyleft = true },
            .{ .package = "umami-fmt", .spdx = "Apache-2.0", .verdict = .allowed },
        },
    });
}
```

## Reference

From [`src/widget/license_matrix.zig`](../../src/widget/license_matrix.zig).

```zig
pub const LicenseMatrix = struct {
    title: []const u8 = "License Policy",
    policy_name: []const u8 = "permissive",
    packages: []const PackageLicense = &.{},
    selected: usize = 0,
    waive_requested: ?usize = null,
    show_copyleft: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No dependency licenses scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    review_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    spdx_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn deniedCount(self: LicenseMatrix) usize;

    pub fn takeWaive(self: *LicenseMatrix) ?usize;

    pub fn verdictTag(v: PolicyVerdict) []const u8;

    pub fn handleKey(self: *LicenseMatrix, key: Key) bool;

    pub fn handleMouse(self: *LicenseMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LicenseMatrix, area: Rect, buf: *Buffer) void;
};

pub const PolicyVerdict = enum {
    allowed,
    review,
    denied,
};

pub const PackageLicense = struct {
    package: []const u8,
    spdx: []const u8,
    verdict: PolicyVerdict = .allowed,
    copyleft: bool = false,
    attribution_ok: bool = true,
};
```
