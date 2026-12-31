//! `ReleaseAssets`: published release tarballs and binaries table with target
//! triple, SHA-256 digest prefix, byte size, and download count.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ReleaseAssetEntry = struct {
    filename: []const u8,
    target: []const u8 = "",
    sha256: []const u8 = "",
    size_kb: u32 = 0,
    downloads: u32 = 0,
};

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

    pub fn totalDownloads(self: ReleaseAssets) u64 {
        var sum: u64 = 0;
        for (self.assets) |a| {
            sum +|= a.downloads;
        }
        return sum;
    }

    pub fn takeDownload(self: *ReleaseAssets) ?usize {
        const d = self.download_requested;
        self.download_requested = null;
        return d;
    }

    pub fn handleKey(self: *ReleaseAssets, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_digests = !self.show_digests;
            return true;
        }
        const n = self.assets.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('d', .{})) {
            self.download_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ReleaseAssets, event: MouseEvent, area: Rect) bool {
        const n = self.assets.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.download_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReleaseAssets, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.assets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tag_st = self.tag_success_style.over(self.style);
        const trg_st = self.target_info_style.over(self.style);
        const dl_st = self.dl_accent_style.over(self.style);
        const hsh_st = self.hash_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} assets ({d} dl)", .{ n, self.totalDownloads() }, dl_st, buf);
            var tbuf: [48]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "Release {s}", .{self.tag_name}) catch self.tag_name;
            rows.cut(hdr, ttxt, tag_st, buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const a = self.assets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, " ▼{d}", .{a.downloads}, dl_st, buf);
            rem = rows.rightFmt(rem, 4, " {d}KB", .{a.size_kb}, meta, buf);

            rem = rows.left(
                rem,
                a.filename,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (a.target.len > 0) {
                var gbuf: [28]u8 = undefined;
                const gtxt = std.fmt.bufPrint(&gbuf, " [{s}]", .{a.target}) catch "";
                rem = rows.left(rem, gtxt, trg_st, buf);
            }

            if (self.show_digests and a.sha256.len > 0) {
                var sbuf: [24]u8 = undefined;
                const stxt = std.fmt.bufPrint(&sbuf, " #{s}", .{a.sha256}) catch "";
                rows.cut(rem, stxt, hsh_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "release assets totals download counts and toggles SHA-256 digests" {
    var ra: ReleaseAssets = .{
        .tag_name = "v1.4.0",
        .assets = &.{
            .{ .filename = "bistro-macos.tar.gz", .target = "aarch64", .sha256 = "e4b912a", .size_kb = 1840, .downloads = 620 },
            .{ .filename = "bistro-linux.tar.gz", .target = "x86_64", .sha256 = "7c10f3d", .size_kb = 2110, .downloads = 940 },
        },
    };
    try testing.expectEqual(@as(u64, 1560), ra.totalDownloads());
    try testing.expect(ra.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ra.selected);
    try testing.expect(ra.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expectEqual(@as(?usize, 1), ra.takeDownload());
    try testing.expect(ra.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!ra.show_digests);
    try testing.expect(ra.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ra.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ra.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ra, "");
    try expectRender(testing.allocator, 1, 1, ReleaseAssets{}, "N");
}
