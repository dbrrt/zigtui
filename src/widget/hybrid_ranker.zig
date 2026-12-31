//! `HybridRanker`: side-by-side BM25 lexical vs dense vector Reciprocal Rank
//! Fusion (`RRF`) breakdown with tunable lexical/vector fusion weight.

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

pub const HybridCandidate = struct {
    doc_id: []const u8,
    title: []const u8,
    bm25_rank: u16,
    vector_rank: u16,
};

pub const HybridRanker = struct {
    title: []const u8 = "Hybrid RRF Ranker",
    lexical_weight: f64 = 0.4,
    rrf_k: u16 = 60,
    candidates: []const HybridCandidate = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No retrieval candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fused_success_style: Style = Style.default.withFg(.green).withBold(),
    lex_warning_style: Style = Style.default.withFg(.yellow),
    vec_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanWeight(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.4;
    }

    pub fn rrfScore(self: HybridRanker, c: HybridCandidate) f64 {
        const w = cleanWeight(self.lexical_weight);
        const kf: f64 = @floatFromInt(@max(@as(u16, 1), self.rrf_k));
        const br: f64 = @floatFromInt(@max(@as(u16, 1), c.bm25_rank));
        const vr: f64 = @floatFromInt(@max(@as(u16, 1), c.vector_rank));
        return (w / (kf + br)) + ((1.0 - w) / (kf + vr));
    }

    pub fn handleKey(self: *HybridRanker, key: Key) bool {
        const n = self.candidates.len;
        if (!self.focused) return false;
        if (key.is(.left) or key.matches('h', .{})) {
            self.lexical_weight = std.math.clamp(cleanWeight(self.lexical_weight) - 0.05, 0.0, 1.0);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.lexical_weight = std.math.clamp(cleanWeight(self.lexical_weight) + 0.05, 0.0, 1.0);
            return true;
        }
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
        return false;
    }

    pub fn handleMouse(self: *HybridRanker, event: MouseEvent, area: Rect) bool {
        const n = self.candidates.len;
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

    pub fn render(self: HybridRanker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.candidates.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const w = cleanWeight(self.lexical_weight);
        const lex_pct: u32 = @intFromFloat(@round(w * 100.0));
        const vec_pct: u32 = 100 -| lex_pct;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "BM25:{d}% Vec:{d}% k={d}",
                .{ lex_pct, vec_pct, @max(@as(u16, 1), self.rrf_k) },
                self.fused_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const lex_st = self.lex_warning_style.over(self.style);
        const vec_st = self.vec_info_style.over(self.style);
        const fus_st = self.fused_success_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const c = self.candidates[idx];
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
            var sbuf: [16]u8 = undefined;
            // Scale RRF score by 1000 so `0.0161` displays crisply as `16.1`.
            const scaled = self.rrfScore(c) * 1000.0;
            rem = rows.rightFmt(rem, 4, "rrf:{s}", .{format.compact(scaled, &sbuf)}, fus_st, buf);
            rem = rows.rightFmt(rem, 4, "V#{d:<2} ", .{c.vector_rank}, vec_st, buf);
            rem = rows.rightFmt(rem, 4, "L#{d:<2} ", .{c.bm25_rank}, lex_st, buf);

            var ibuf: [20]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "{s} ", .{c.doc_id}) catch c.doc_id;
            rem = rows.left(rem, itxt, meta, buf);

            rows.cut(
                rem,
                c.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hybrid ranker computes reciprocal rank fusion and tunes lexical weight" {
    var hr: HybridRanker = .{
        .title = "Hybrid Recipe Fusion",
        .lexical_weight = 0.4,
        .rrf_k = 60,
        .candidates = &.{
            .{ .doc_id = "d12", .title = "Saffron Bouillabaisse", .bm25_rank = 1, .vector_rank = 2 },
            .{ .doc_id = "d04", .title = "Marseille Fish Broth", .bm25_rank = 5, .vector_rank = 1 },
            .{ .doc_id = "d19", .title = "Rouille Garlic Emulsion", .bm25_rank = 2, .vector_rank = 6 },
        },
    };
    try testing.expect(hr.rrfScore(hr.candidates[0]) > hr.rrfScore(hr.candidates[2]));
    try testing.expect(hr.handleKey(.{ .code = .right }));
    try testing.expect(hr.lexical_weight > 0.42);
    try testing.expect(hr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hr.selected);
    try testing.expect(hr.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 54, 5)));
    try testing.expectEqual(@as(usize, 2), hr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 54, 5));
    defer buf.deinit();
    hr.render(.init(0, 0, 54, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hr, "");
    try expectRender(testing.allocator, 1, 1, HybridRanker{}, "N");
}
