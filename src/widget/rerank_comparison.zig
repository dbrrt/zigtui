//! `RerankComparison`: before-and-after cross-encoder reranking list displaying
//! rank movement arrows (`▲+N`, `▼-N`, `=`), relevance bars, and cross scores.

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

pub const RerankHit = struct {
    title: []const u8,
    initial_rank: u16,
    reranked_rank: u16,
    score: f64,
};

pub const RerankComparison = struct {
    title: []const u8 = "Cross-Encoder Rerank",
    reranker_model: []const u8 = "bge-reranker-v2",
    hits: []const RerankHit = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No reranked hits",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green).withBold(),
    demoted_danger_style: Style = Style.default.withFg(.red),
    steady_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanScore(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn rankDelta(h: RerankHit) i32 {
        return @as(i32, h.initial_rank) - @as(i32, h.reranked_rank);
    }

    pub fn promotedCount(self: RerankComparison) usize {
        var count: usize = 0;
        for (self.hits) |h| {
            if (rankDelta(h) > 0) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *RerankComparison, key: Key) bool {
        const n = self.hits.len;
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

    pub fn handleMouse(self: *RerankComparison, event: MouseEvent, area: Rect) bool {
        const n = self.hits.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: RerankComparison, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.hits.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const promo = self.promotedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} ▲{d}",
                .{ self.reranker_model, promo },
                self.promoted_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const h = self.hits[idx];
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
            const delta = rankDelta(h);
            const d_st = if (delta > 0)
                self.promoted_success_style.over(self.style)
            else if (delta < 0)
                self.demoted_danger_style.over(self.style)
            else
                self.steady_info_style.over(self.style);

            const sc = cleanScore(h.score);
            var sbuf: [16]u8 = undefined;
            rem = rows.rightFmt(rem, 4, " {s}", .{format.compact(sc, &sbuf)}, d_st, buf);

            if (rem.width >= 16) {
                const bar_w: u16 = 6;
                const filled: u16 = @intFromFloat(@round(sc * @as(f64, @floatFromInt(bar_w))));
                var bc: u16 = 0;
                while (bc < bar_w) : (bc += 1) {
                    _ = buf.setCell(
                        rem.right() - bar_w + bc,
                        y,
                        if (bc < filled) "█" else "░",
                        if (bc < filled) d_st else trk_st,
                    );
                }
                rem.width -|= bar_w;
            }

            var rbuf: [28]u8 = undefined;
            const rtxt = if (delta > 0)
                std.fmt.bufPrint(&rbuf, "#{d} ▲+{d} ", .{ h.reranked_rank, delta }) catch ""
            else if (delta < 0)
                std.fmt.bufPrint(&rbuf, "#{d} ▼{d} ", .{ h.reranked_rank, delta }) catch ""
            else
                std.fmt.bufPrint(&rbuf, "#{d} =0  ", .{h.reranked_rank}) catch "";
            rem = rows.left(rem, rtxt, d_st, buf);

            rows.cut(
                rem,
                h.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rerank comparison computes rank movement deltas and counts promotions" {
    var rc: RerankComparison = .{
        .title = "Cross-Encoder Rerank",
        .reranker_model = "bge-reranker-v2",
        .hits = &.{
            .{ .title = "Classic Brown Veal Stock", .initial_rank = 6, .reranked_rank = 1, .score = 0.96 },
            .{ .title = "Demi-Glace Reduction Ratio", .initial_rank = 2, .reranked_rank = 2, .score = 0.89 },
            .{ .title = "Quick Chicken Bouillon", .initial_rank = 1, .reranked_rank = 3, .score = 0.54 },
        },
    };
    try testing.expectEqual(@as(i32, 5), RerankComparison.rankDelta(rc.hits[0]));
    try testing.expectEqual(@as(usize, 1), rc.promotedCount());
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expectEqual(@as(usize, 2), rc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    rc.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RerankComparison{}, "N");
}
