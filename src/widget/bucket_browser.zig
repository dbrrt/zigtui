//! `BucketBrowser`: object-storage prefix browser displaying bucket path,
//! prefix folders, storage class, ETag, formatted byte size, and modified age.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const StorageClass = enum { standard, infrequent, archive };

pub const BucketObject = struct {
    key: []const u8,
    is_prefix: bool = false,
    storage_class: StorageClass = .standard,
    etag: []const u8 = "",
    size_bytes: u64 = 0,
    modified: []const u8 = "",
};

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
    pub fn takePicked(self: *BucketBrowser) ?usize {
        return rows.take(&self.picked);
    }

    /// Whether navigating to the parent prefix (`Backspace`) was requested, once.
    pub fn takeUpRequest(self: *BucketBrowser) bool {
        defer self.up_requested = false;
        return self.up_requested;
    }

    fn bodyArea(self: BucketBrowser, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *BucketBrowser, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.backspace)) {
            self.up_requested = true;
            return true;
        }
        return rows.pickKey(self, key, "picked", self.objects.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *BucketBrowser, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.objects.len);
    }

    pub fn render(self: BucketBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var total_bytes: u64 = 0;
        for (self.objects) |o| {
            if (!o.is_prefix) total_bytes +|= o.size_bytes;
        }

        if (self.show_header and area.height > 1) {
            var sbuf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                10,
                "{d} items · {s}",
                .{ self.objects.len, format.size(total_bytes, &sbuf) },
                meta,
                buf,
            );
            var pbuf: [160]u8 = undefined;
            const path = std.fmt.bufPrint(&pbuf, "s3://{s}/{s}", .{ self.bucket, self.prefix }) catch self.bucket;
            rows.cut(hdr, path, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.objects.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.objects.len - 1);
        var it = rows.visible(self, self.objects.len, body);
        while (it.next()) |row| {
            const obj = self.objects[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const accent = self.prefix_accent_style.over(base);

            var rest = rows.left(row.rect, if (obj.is_prefix) "▸ " else "  ", if (obj.is_prefix) accent else row_meta, buf);
            if (obj.modified.len > 0) {
                rest = rows.right(rest, obj.modified, 10, row_meta, buf);
            }
            if (obj.is_prefix) {
                rest = rows.right(rest, "PRE", 8, accent, buf);
            } else {
                var sbuf: [32]u8 = undefined;
                rest = rows.right(rest, format.size(obj.size_bytes, &sbuf), 8, base, buf);
                const cls_txt: []const u8 = switch (obj.storage_class) {
                    .standard => "STD",
                    .infrequent => "IA",
                    .archive => "ARC",
                };
                const cls_st = switch (obj.storage_class) {
                    .standard => row_meta,
                    .infrequent => accent,
                    .archive => self.archive_warning_style.over(base),
                };
                rest = rows.right(rest, cls_txt, 8, cls_st, buf);
                if (obj.etag.len > 0) {
                    const clipped = obj.etag[0..@min(obj.etag.len, 7)];
                    rest = rows.right(rest, clipped, 10, row_meta, buf);
                }
            }
            rows.cut(rest, obj.key, if (obj.is_prefix) accent else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bucket browser renders prefix URI, folders, storage classes, etags and sizes" {
    var bb: BucketBrowser = .{
        .bucket = "pos-backups",
        .prefix = "2025-04/",
        .objects = &.{
            .{ .key = "wal/", .is_prefix = true },
            .{ .key = "orders.parquet", .storage_class = .standard, .etag = "9f4c2a1", .size_bytes = 2048, .modified = "2h ago" },
            .{ .key = "ledger.tar.zst", .storage_class = .archive, .etag = "31b8e0d", .size_bytes = 1024, .modified = "5d ago" },
        },
    };
    try expectRender(
        testing.allocator,
        54,
        4,
        bb,
        \\s3://pos-backups/2025-04/            3 items · 3.0 KiB
        \\▸ wal/                                             PRE
        \\  orders.parquet            9f4c2a1 STD 2.0 KiB 2h ago
        \\  ledger.tar.zst            31b8e0d ARC 1.0 KiB 5d ago
        ,
    );
    const area: Rect = .init(0, 0, 54, 4);
    try testing.expect(bb.handleKey(.{ .code = .backspace }, area));
    try testing.expect(bb.takeUpRequest());
    try testing.expect(bb.handleKey(.{ .code = .down }, area));
    try testing.expect(bb.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), bb.takePicked().?);
    try expectRender(testing.allocator, 0, 0, bb, "");
    try expectRender(testing.allocator, 1, 1, BucketBrowser{}, "E");
}
