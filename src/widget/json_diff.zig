//! `JsonDiff`: structural comparison of two JSON values by path, showing added,
//! removed, and changed keys with change-kind filtering (`f`).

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

pub const JsonDiffKind = enum { added, removed, changed, unchanged };

pub const JsonDiffFilter = enum { all, changes_only, added, removed, changed };

pub const JsonDiffEntry = struct {
    path: []const u8,
    kind: JsonDiffKind = .changed,
    before: []const u8 = "",
    after: []const u8 = "",
};

pub const JsonDiff = struct {
    title: []const u8 = "json diff",
    entries: []const JsonDiffEntry = &.{},
    filter: JsonDiffFilter = .all,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No JSON differences",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    path_accent_style: Style = Style.default.withFg(.cyan),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    changed_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Source entry index picked with Enter or double-click, once.
    pub fn takePicked(self: *JsonDiff) ?usize {
        return rows.take(&self.picked);
    }

    fn matches(self: JsonDiff, e: JsonDiffEntry) bool {
        return switch (self.filter) {
            .all => true,
            .changes_only => e.kind != .unchanged,
            .added => e.kind == .added,
            .removed => e.kind == .removed,
            .changed => e.kind == .changed,
        };
    }

    fn visibleCount(self: JsonDiff) usize {
        var n: usize = 0;
        for (self.entries) |e| {
            if (self.matches(e)) n += 1;
        }
        return n;
    }

    fn sourceIndex(self: JsonDiff, vis_idx: usize) ?usize {
        var k: usize = 0;
        for (self.entries, 0..) |e, i| {
            if (!self.matches(e)) continue;
            if (k == vis_idx) return i;
            k += 1;
        }
        return null;
    }

    fn bodyArea(self: JsonDiff, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *JsonDiff, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.filter = switch (self.filter) {
                .all => .changes_only,
                .changes_only => .added,
                .added => .removed,
                .removed => .changed,
                .changed => .all,
            };
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        const total = self.visibleCount();
        if (total == 0) return false;
        if (key.is(.enter)) {
            self.picked = self.sourceIndex(@min(self.selected, total - 1));
            return true;
        }
        return rows.handleKey(self, key, total, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *JsonDiff, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        const hit = rows.handleMouse(self, event, self.bodyArea(area), total);
        if (hit == .row and event.clicks == 2) {
            self.picked = self.sourceIndex(hit.row);
        }
        return hit != .none;
    }

    pub fn render(self: JsonDiff, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var added_n: usize = 0;
        var removed_n: usize = 0;
        var changed_n: usize = 0;
        for (self.entries) |e| switch (e.kind) {
            .added => added_n += 1,
            .removed => removed_n += 1,
            .changed => changed_n += 1,
            .unchanged => {},
        };

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            const ftag: []const u8 = switch (self.filter) {
                .all => "",
                .changes_only => " [diff]",
                .added => " [+]",
                .removed => " [-]",
                .changed => " [~]",
            };
            hdr = rows.rightFmt(
                hdr,
                8,
                "+{d} -{d} ~{d}{s}",
                .{ added_n, removed_n, changed_n, ftag },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        const total = self.visibleCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, total - 1);
        var it = rows.visible(self, total, body);
        while (it.next()) |row| {
            const src_i = self.sourceIndex(row.index) orelse continue;
            const e = self.entries[src_i];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const add_st = self.added_success_style.over(base);
            const rem_st = self.removed_danger_style.over(base);
            const chg_st = self.changed_warning_style.over(base);

            const sym: []const u8 = switch (e.kind) {
                .added => "+ ",
                .removed => "- ",
                .changed => "~ ",
                .unchanged => "  ",
            };
            const sym_st = switch (e.kind) {
                .added => add_st,
                .removed => rem_st,
                .changed => chg_st,
                .unchanged => row_meta,
            };

            var rest = rows.left(row.rect, sym, sym_st, buf);
            switch (e.kind) {
                .added => rest = rows.right(rest, e.after, 8, add_st, buf),
                .removed => rest = rows.right(rest, e.before, 8, rem_st, buf),
                .changed => {
                    rest = rows.right(rest, e.after, 8, add_st, buf);
                    rest = rows.right(rest, "→", 8, row_meta, buf);
                    rest = rows.right(rest, e.before, 8, rem_st, buf);
                },
                .unchanged => rest = rows.right(rest, if (e.after.len > 0) e.after else e.before, 8, row_meta, buf),
            }
            const pst = if (e.kind == .unchanged) row_meta else self.path_accent_style.over(base);
            rows.cut(rest, e.path, pst, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "json diff renders structural path changes and cycles filter" {
    var jd: JsonDiff = .{
        .title = "menu.json",
        .entries = &.{
            .{ .path = "$.ramen.price", .kind = .changed, .before = "1500", .after = "1650" },
            .{ .path = "$.ramen.ajitama", .kind = .added, .after = "true" },
            .{ .path = "$.ramen.msg", .kind = .removed, .before = "\"yes\"" },
        },
    };
    try expectRender(
        testing.allocator,
        44,
        4,
        jd,
        \\menu.json                           +1 -1 ~1
        \\~ $.ramen.price                  1500 → 1650
        \\+ $.ramen.ajitama                       true
        \\- $.ramen.msg                          "yes"
        ,
    );
    const area: Rect = .init(0, 0, 44, 4);
    try testing.expect(jd.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(JsonDiffFilter.changes_only, jd.filter);
    try testing.expect(jd.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(JsonDiffFilter.added, jd.filter);
    try testing.expect(jd.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), jd.takePicked().?);
    try expectRender(testing.allocator, 0, 0, jd, "");
    try expectRender(testing.allocator, 1, 1, JsonDiff{}, "N");
}
