//! `FileHistoryList`: single-file revision timeline across renames showing
//! commit hash, author, line delta bar, and inline summary.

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

pub const FileRevisionEntry = struct {
    sha: []const u8,
    author: []const u8,
    subject: []const u8,
    added: u16 = 0,
    deleted: u16 = 0,
    renamed_from: []const u8 = "",
};

pub const FileHistoryList = struct {
    file_path: []const u8 = "file.zig",
    revisions: []const FileRevisionEntry = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_renames: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No file history",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sha_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    author_info_style: Style = Style.default.withFg(.cyan),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    del_danger_style: Style = Style.default.withFg(.red).withBold(),
    rename_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn renameCount(self: FileHistoryList) usize {
        var count: usize = 0;
        for (self.revisions) |rv| {
            if (rv.renamed_from.len > 0) count += 1;
        }
        return count;
    }

    pub fn takeDiff(self: *FileHistoryList) ?usize {
        const d = self.diff_requested;
        self.diff_requested = null;
        return d;
    }

    pub fn handleKey(self: *FileHistoryList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_renames = !self.show_renames;
            return true;
        }
        const n = self.revisions.len;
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
            self.diff_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FileHistoryList, event: MouseEvent, area: Rect) bool {
        const n = self.revisions.len;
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
            if (next == cur) self.diff_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FileHistoryList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.revisions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const sha_st = self.sha_accent_style.over(self.style);
        const aut_st = self.author_info_style.over(self.style);
        const add_st = self.add_success_style.over(self.style);
        const del_st = self.del_danger_style.over(self.style);
        const ren_st = self.rename_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} revs ({d} ren)",
                .{ n, self.renameCount() },
                meta,
                buf,
            );
            rows.cut(hdr, self.file_path, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rv = self.revisions[idx];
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
            rem = rows.rightFmt(rem, 4, "-{d}", .{rv.deleted}, del_st, buf);
            rem = rows.rightFmt(rem, 4, " +{d}/", .{rv.added}, add_st, buf);

            rem = rows.left(rem, rv.sha, sha_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rem = rows.left(rem, rv.author, aut_st, buf);
            rem = rows.left(rem, " ", meta, buf);

            if (self.show_renames and rv.renamed_from.len > 0) {
                var rbuf: [32]u8 = undefined;
                const rtxt = std.fmt.bufPrint(&rbuf, "[<={s}] ", .{rv.renamed_from}) catch "";
                rem = rows.left(rem, rtxt, ren_st, buf);
            }

            rows.cut(
                rem,
                rv.subject,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "file history list tracks renames and requests revision diff" {
    var fh: FileHistoryList = .{
        .file_path = "src/demi_glace.zig",
        .revisions = &.{
            .{ .sha = "a18c4f2", .author = "auguste", .subject = "Simmer 12h", .added = 28, .deleted = 6 },
            .{ .sha = "74b9e10", .author = "marie", .subject = "Extract stock", .added = 94, .deleted = 12, .renamed_from = "brown_stock.zig" },
        },
    };
    try testing.expectEqual(@as(usize, 1), fh.renameCount());
    try testing.expect(fh.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fh.selected);
    try testing.expect(fh.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), fh.takeDiff());
    try testing.expect(fh.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!fh.show_renames);
    try testing.expect(fh.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), fh.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fh.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fh, "");
    try expectRender(testing.allocator, 1, 1, FileHistoryList{}, "N");
}
