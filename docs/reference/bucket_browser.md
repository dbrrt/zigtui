# BucketBrowser

`BucketBrowser`: object-storage prefix browser displaying bucket path,
prefix folders, storage class, ETag, formatted byte size, and modified age.

![BucketBrowser](../screenshots/bucket_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBucketBrowser(s: *Stage) !void {
    try s.widget(zui.db.BucketBrowser{
        .bucket = "pos-archives",
        .prefix = "2025-04/",
        .selected = 1,
        .objects = &.{
            .{ .key = "wal/", .is_prefix = true },
            .{ .key = "orders-0418.parquet", .storage_class = .standard, .etag = "9f4c2a1", .size_bytes = 18 * 1024 * 1024, .modified = "2h ago" },
            .{ .key = "receipts-0417.tar.zst", .storage_class = .infrequent, .etag = "4c10e7b", .size_bytes = 84 * 1024 * 1024, .modified = "1d ago" },
            .{ .key = "ledger-q1.tar.zst", .storage_class = .archive, .etag = "31b8e0d", .size_bytes = 412 * 1024 * 1024, .modified = "18d ago" },
        },
    });
}
```

## Reference

From [`src/widget/bucket_browser.zig`](../../src/widget/bucket_browser.zig).

```zig
pub const BucketBrowser = struct {
    bucket: []const u8 = "bucket",
    prefix: []const u8 = "",
    objects: []const BucketObject = &.{},
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    up_requested: bool = false,
    empty_text: []const u8 = "Empty prefix",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    prefix_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    archive_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Object or prefix index opened with Enter or double-click, once.
    pub fn takePicked(self: *BucketBrowser) ?usize;

    /// Whether navigating to the parent prefix (`Backspace`) was requested, once.
    pub fn takeUpRequest(self: *BucketBrowser) bool;

    pub fn handleKey(self: *BucketBrowser, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *BucketBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BucketBrowser, area: Rect, buf: *Buffer) void;
};

pub const StorageClass = enum { standard, infrequent, archive };

pub const BucketObject = struct {
    key: []const u8,
    is_prefix: bool = false,
    storage_class: StorageClass = .standard,
    etag: []const u8 = "",
    size_bytes: u64 = 0,
    modified: []const u8 = "",
};
```
