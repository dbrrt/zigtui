//! `QueryRewriteCard`: multi-query retrieval expansion card displaying the
//! original user question alongside decomposed sub-queries and hit counts.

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

pub const SubQueryItem = struct {
    strategy: []const u8 = "expand",
    query: []const u8,
    hits: u16 = 0,
};

pub const QueryRewriteCard = struct {
    title: []const u8 = "Query Expansion",
    original_query: []const u8 = "",
    sub_queries: []const SubQueryItem = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No expanded sub-queries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    orig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    strategy_accent_style: Style = Style.default.withFg(.magenta),
    hits_success_style: Style = Style.default.withFg(.green).withBold(),
    zero_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalHits(self: QueryRewriteCard) u32 {
        var sum: u32 = 0;
        for (self.sub_queries) |sq| sum += sq.hits;
        return sum;
    }

    pub fn handleKey(self: *QueryRewriteCard, key: Key) bool {
        const n = self.sub_queries.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *QueryRewriteCard, event: MouseEvent, area: Rect) bool {
        const n = self.sub_queries.len;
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
            const orig_rows: u16 = @intFromBool(self.original_query.len > 0 and body.height > 1);
            const list_area = rows.below(body, orig_rows);
            if (!list_area.contains(event.position())) return false;
            const vis: usize = list_area.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - list_area.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: QueryRewriteCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.sub_queries.len;
        if (n == 0 and self.original_query.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const hits = self.totalHits();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} sub-q {d} hits",
                .{ n, hits },
                if (hits > 0) self.hits_success_style.over(self.style) else self.zero_warning_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        var row_off: u16 = 0;
        if (self.original_query.len > 0 and body.height > 1) {
            var qrow = rows.rowRect(body, 0);
            qrow = rows.left(qrow, "  Q: ", meta, buf);
            rows.cut(qrow, self.original_query, self.orig_info_style.over(self.style), buf);
            row_off = 1;
        }

        const list_area = rows.below(body, row_off);
        if (list_area.isEmpty() or n == 0) return;

        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const str_st = self.strategy_accent_style.over(self.style);
        const hit_st = self.hits_success_style.over(self.style);
        const zero_st = self.zero_warning_style.over(self.style);

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sq = self.sub_queries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                4,
                "{d} hits",
                .{sq.hits},
                if (sq.hits > 0) hit_st else zero_st,
                buf,
            );

            var sbuf: [28]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "▸ [{s}] ", .{sq.strategy}) catch sq.strategy;
            rem = rows.left(rem, stxt, str_st, buf);

            rows.cut(
                rem,
                sq.query,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "query rewrite card sums expanded hits and navigates sub-queries" {
    var qrc: QueryRewriteCard = .{
        .title = "Query Rewrite",
        .original_query = "Why did my hollandaise split and how do I fix it?",
        .sub_queries = &.{
            .{ .strategy = "decomp", .query = "hollandaise emulsion breaking temperature causes", .hits = 14 },
            .{ .strategy = "hyde", .query = "whisk warm water or fresh yolk to re-emulsify butter", .hits = 9 },
            .{ .strategy = "lexical", .query = "\"split hollandaise\" rescue ratio", .hits = 0 },
        },
    };
    try testing.expectEqual(@as(u32, 23), qrc.totalHits());
    try testing.expect(qrc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), qrc.selected);
    try testing.expect(qrc.handleMouse(.{ .col = 8, .row = 4, .button = .left, .action = .press }, .init(0, 0, 54, 6)));
    try testing.expectEqual(@as(usize, 2), qrc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 54, 6));
    defer buf.deinit();
    qrc.render(.init(0, 0, 54, 6), &buf);
    try expectRender(testing.allocator, 0, 0, qrc, "");
    try expectRender(testing.allocator, 1, 1, QueryRewriteCard{}, "N");
}
