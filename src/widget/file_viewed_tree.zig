//! `FileViewedTree`: PR changed-files tree with `viewed` checkboxes,
//! since-last-review dirty badges, and `+add/-del` diff-line bars.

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

pub const ViewedFileNode = struct {
    path: []const u8,
    viewed: bool = false,
    dirty_since_review: bool = false,
    added: u16 = 0,
    deleted: u16 = 0,
};

pub const FileViewedTree = struct {
    title: []const u8 = "PR Changed Files",
    files: []const ViewedFileNode = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_diff_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No changed files in PR",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    viewed_success_style: Style = Style.default.withFg(.green).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    add_info_style: Style = Style.default.withFg(.green),
    del_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn viewedCount(self: FileViewedTree) usize {
        var count: usize = 0;
        for (self.files) |f| {
            if (f.viewed and !f.dirty_since_review) count += 1;
        }
        return count;
    }

    pub fn dirtyCount(self: FileViewedTree) usize {
        var count: usize = 0;
        for (self.files) |f| {
            if (f.dirty_since_review) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *FileViewedTree) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *FileViewedTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_diff_bars = !self.show_diff_bars;
            return true;
        }
        const n = self.files.len;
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
        if (key.is(.enter) or key.matches(' ', .{}) or key.matches('v', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FileViewedTree, event: MouseEvent, area: Rect) bool {
        const n = self.files.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FileViewedTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.files.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const vwd_st = self.viewed_success_style.over(self.style);
        const drt_st = self.dirty_warning_style.over(self.style);
        const add_st = self.add_info_style.over(self.style);
        const del_st = self.del_danger_style.over(self.style);

        const v_cnt = self.viewedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} viewed ({d} new)",
                .{ v_cnt, n, self.dirtyCount() },
                if (v_cnt == n) vwd_st else drt_st,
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
            const f = self.files[idx];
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
            if (self.show_diff_bars) {
                rem = rows.rightFmt(rem, 4, "-{d}", .{f.deleted}, del_st, buf);
                rem = rows.rightFmt(rem, 4, " +{d}/", .{f.added}, add_st, buf);
            }
            if (f.dirty_since_review) {
                rem = rows.right(rem, " [NEW]", 4, drt_st, buf);
            }

            const box = if (f.dirty_since_review) "[~] " else if (f.viewed) "[✓] " else "[ ] ";
            const b_st = if (f.dirty_since_review) drt_st else if (f.viewed) vwd_st else meta;
            rem = rows.left(rem, box, b_st, buf);

            rows.cut(
                rem,
                f.path,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (f.viewed and !f.dirty_since_review)
                    meta
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "file viewed tree tracks viewed PR files and dirty-since-review badges" {
    var fv: FileViewedTree = .{
        .files = &.{
            .{ .path = "src/stock.zig", .viewed = true, .added = 24, .deleted = 5 },
            .{ .path = "src/sauce.zig", .viewed = true, .dirty_since_review = true, .added = 12, .deleted = 3 },
            .{ .path = "src/plate.zig", .viewed = false, .added = 41, .deleted = 0 },
        },
    };
    try testing.expectEqual(@as(usize, 1), fv.viewedCount());
    try testing.expectEqual(@as(usize, 1), fv.dirtyCount());
    try testing.expect(fv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fv.selected);
    try testing.expect(fv.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expectEqual(@as(?usize, 1), fv.takeToggle());
    try testing.expect(fv.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!fv.show_diff_bars);
    try testing.expect(fv.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), fv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fv, "");
    try expectRender(testing.allocator, 1, 1, FileViewedTree{}, "N");
}
