# VendorAuditList

`VendorAuditList`: vendored third-party directories table tracking
upstream URL, pinned commit, local patch count, and upstream drift.

![VendorAuditList](../screenshots/vendor_audit_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVendorAuditList(s: *Stage) !void {
    try s.widget(zui.code.VendorAuditList{
        .title = "Vendored Directories",
        .dirs = &.{
            .{ .dir = "vendor/sqlite", .upstream = "sqlite.org/src", .pinned_rev = "3.46.1", .local_patches = 0, .behind_commits = 0 },
            .{ .dir = "vendor/stb", .upstream = "nothings/stb", .pinned_rev = "af1a5bc", .local_patches = 2, .behind_commits = 14 },
            .{ .dir = "vendor/zstd", .upstream = "facebook/zstd", .pinned_rev = "v1.5.6", .local_patches = 1, .behind_commits = 0 },
            .{ .dir = "vendor/bearssl", .upstream = "bearssl.org", .pinned_rev = "79c060e", .local_patches = 0, .behind_commits = 3 },
        },
    });
}
```

## Reference

From [`src/widget/vendor_audit_list.zig`](../../src/widget/vendor_audit_list.zig).

```zig
pub const VendorAuditList = struct {
    title: []const u8 = "Vendored Directories",
    dirs: []const VendoredDir = &.{},
    selected: usize = 0,
    sync_requested: ?usize = null,
    show_upstream: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No vendored directories",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    patch_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drift_danger_style: Style = Style.default.withFg(.red).withBold(),
    rev_info_style: Style = Style.default.withFg(.cyan),
    url_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn driftedCount(self: VendorAuditList) usize;

    pub fn takeSync(self: *VendorAuditList) ?usize;

    pub fn handleKey(self: *VendorAuditList, key: Key) bool;

    pub fn handleMouse(self: *VendorAuditList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VendorAuditList, area: Rect, buf: *Buffer) void;
};

pub const VendoredDir = struct {
    dir: []const u8,
    upstream: []const u8 = "",
    pinned_rev: []const u8 = "",
    local_patches: u16 = 0,
    behind_commits: u16 = 0,
};
```
