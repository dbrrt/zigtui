//! `VendorAuditList`: vendored third-party directories table tracking
//! upstream URL, pinned commit, local patch count, and upstream drift.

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

pub const VendoredDir = struct {
    dir: []const u8,
    upstream: []const u8 = "",
    pinned_rev: []const u8 = "",
    local_patches: u16 = 0,
    behind_commits: u16 = 0,
};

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

    pub fn driftedCount(self: VendorAuditList) usize {
        var count: usize = 0;
        for (self.dirs) |d| {
            if (d.behind_commits > 0) count += 1;
        }
        return count;
    }

    pub fn takeSync(self: *VendorAuditList) ?usize {
        const s = self.sync_requested;
        self.sync_requested = null;
        return s;
    }

    pub fn handleKey(self: *VendorAuditList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_upstream = !self.show_upstream;
            return true;
        }
        const n = self.dirs.len;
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
        if (key.is(.enter) or key.matches('s', .{})) {
            self.sync_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *VendorAuditList, event: MouseEvent, area: Rect) bool {
        const n = self.dirs.len;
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
            if (next == cur) self.sync_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: VendorAuditList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.dirs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cln_st = self.clean_success_style.over(self.style);
        const pat_st = self.patch_warning_style.over(self.style);
        const drf_st = self.drift_danger_style.over(self.style);
        const rev_st = self.rev_info_style.over(self.style);
        const url_st = self.url_muted_style.over(self.style);

        const drf = self.driftedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} dirs ({d} behind)",
                .{ n, drf },
                if (drf > 0) drf_st else cln_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const d = self.dirs[idx];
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
            rem = rows.rightFmt(
                rem,
                4,
                " -{d}c",
                .{d.behind_commits},
                if (d.behind_commits > 0) drf_st else cln_st,
                buf,
            );
            rem = rows.rightFmt(
                rem,
                4,
                " +{d}p",
                .{d.local_patches},
                if (d.local_patches > 0) pat_st else meta,
                buf,
            );

            var dbuf: [24]u8 = undefined;
            const dtxt = std.fmt.bufPrint(&dbuf, "{s:<14} ", .{d.dir}) catch d.dir;
            rem = rows.left(
                rem,
                dtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (d.pinned_rev.len > 0) {
                var rbuf: [16]u8 = undefined;
                const rtxt = std.fmt.bufPrint(&rbuf, "@{s} ", .{d.pinned_rev}) catch "";
                rem = rows.left(rem, rtxt, rev_st, buf);
            }

            if (self.show_upstream and d.upstream.len > 0) {
                rows.cut(rem, d.upstream, url_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "vendor audit list tracks upstream commit drift and local patches" {
    var va: VendorAuditList = .{
        .dirs = &.{
            .{ .dir = "vendor/sqlite", .upstream = "sqlite.org/src", .pinned_rev = "3.46.1", .local_patches = 0, .behind_commits = 0 },
            .{ .dir = "vendor/stb", .upstream = "github.com/nothings/stb", .pinned_rev = "af1a5bc", .local_patches = 2, .behind_commits = 14 },
        },
    };
    try testing.expectEqual(@as(usize, 1), va.driftedCount());
    try testing.expect(va.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), va.selected);
    try testing.expect(va.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), va.takeSync());
    try testing.expect(va.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!va.show_upstream);
    try testing.expect(va.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), va.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    va.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, va, "");
    try expectRender(testing.allocator, 1, 1, VendorAuditList{}, "N");
}
