# ReleaseAssets

`ReleaseAssets`: published release tarballs and binaries table with target
triple, SHA-256 digest prefix, byte size, and download count.

![ReleaseAssets](../screenshots/release_assets.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReleaseAssets(s: *Stage) !void {
    try s.widget(zui.git.ReleaseAssets{
        .tag_name = "v1.4.0",
        .assets = &.{
            .{ .filename = "bistro-macos.tar.gz", .target = "aarch64", .sha256 = "e4b912a", .size_kb = 1840, .downloads = 620 },
            .{ .filename = "bistro-linux.tar.gz", .target = "x86_64", .sha256 = "7c10f3d", .size_kb = 2110, .downloads = 940 },
            .{ .filename = "bistro-arm64.tar.gz", .target = "linux64", .sha256 = "3a98d4c", .size_kb = 1960, .downloads = 385 },
            .{ .filename = "bistro-win64.zip", .target = "win-x64", .sha256 = "9f52b1e", .size_kb = 2290, .downloads = 410 },
        },
    });
}
```

## Reference

From [`src/widget/release_assets.zig`](../../src/widget/release_assets.zig).

```zig
pub const ReleaseAssets = struct {
    tag_name: []const u8 = "v1.0.0",
    assets: []const ReleaseAssetEntry = &.{},
    selected: usize = 0,
    download_requested: ?usize = null,
    show_digests: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No release assets uploaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_success_style: Style = Style.default.withFg(.green).withBold(),
    target_info_style: Style = Style.default.withFg(.cyan),
    dl_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    hash_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalDownloads(self: ReleaseAssets) u64;

    pub fn takeDownload(self: *ReleaseAssets) ?usize;

    pub fn handleKey(self: *ReleaseAssets, key: Key) bool;

    pub fn handleMouse(self: *ReleaseAssets, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReleaseAssets, area: Rect, buf: *Buffer) void;
};

pub const ReleaseAssetEntry = struct {
    filename: []const u8,
    target: []const u8 = "",
    sha256: []const u8 = "",
    size_kb: u32 = 0,
    downloads: u32 = 0,
};
```
