//! `ChunkSplitter`: live document chunking preview marking chunk boundaries,
//! token budgets, budget-overflow warnings, and overlap regions.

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

pub const SplitChunk = struct {
    index: u16,
    tokens: u16,
    overlap_tokens: u16 = 0,
    excerpt: []const u8,
};

pub const ChunkSplitter = struct {
    title: []const u8 = "Chunk Splitter",
    chunk_size: u16 = 256,
    overlap_size: u16 = 32,
    chunks: []const SplitChunk = &.{},
    selected: usize = 0,
    show_overlap: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No document chunks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    chunk_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    overlap_warning_style: Style = Style.default.withFg(.yellow),
    over_danger_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalTokens(self: ChunkSplitter) u64 {
        var sum: u64 = 0;
        for (self.chunks) |c| sum += c.tokens;
        return sum;
    }

    pub fn overflowCount(self: ChunkSplitter) usize {
        var count: usize = 0;
        const cap = @max(@as(u16, 1), self.chunk_size);
        for (self.chunks) |c| {
            if (c.tokens > cap) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *ChunkSplitter, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_overlap = !self.show_overlap;
            return true;
        }
        const n = self.chunks.len;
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

    pub fn handleMouse(self: *ChunkSplitter, event: MouseEvent, area: Rect) bool {
        const n = self.chunks.len;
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

    pub fn render(self: ChunkSplitter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.chunks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cap = @max(@as(u16, 1), self.chunk_size);
        const over_n = self.overflowCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_overlap) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{d}ch sz:{d} ovl:{d}",
                    .{ n, cap, self.overlap_size },
                    if (over_n > 0) self.over_danger_style.over(self.style) else meta,
                    buf,
                );
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d}ch sz:{d}", .{ n, cap }, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const chk_st = self.chunk_accent_style.over(self.style);
        const ovl_st = self.overlap_warning_style.over(self.style);
        const err_st = self.over_danger_style.over(self.style);
        const brd_st = self.border_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const c = self.chunks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else "├",
                if (is_sel) self.selected_style.over(self.style) else brd_st,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            const over = c.tokens > cap;
            rem = rows.rightFmt(
                rem,
                4,
                "{d}/{d}t",
                .{ c.tokens, cap },
                if (over) err_st else meta,
                buf,
            );
            if (self.show_overlap and c.overlap_tokens > 0) {
                rem = rows.rightFmt(rem, 4, "+{d}ovl ", .{c.overlap_tokens}, ovl_st, buf);
            }

            var ibuf: [20]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "[#{d:0>2}] ", .{c.index}) catch "";
            rem = rows.left(
                rem,
                itxt,
                if (is_sel) self.selected_style.over(self.style) else chk_st,
                buf,
            );

            rows.cut(
                rem,
                c.excerpt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "chunk splitter flags over-budget chunks and toggles overlap badges" {
    var cs: ChunkSplitter = .{
        .title = "Cookbook Chunker",
        .chunk_size = 256,
        .overlap_size = 32,
        .chunks = &.{
            .{ .index = 1, .tokens = 244, .overlap_tokens = 0, .excerpt = "Chapter 3: Stocks and Mother Sauces..." },
            .{ .index = 2, .tokens = 252, .overlap_tokens = 32, .excerpt = "...simmer veal bones 8h, skim..." },
            .{ .index = 3, .tokens = 278, .overlap_tokens = 32, .excerpt = "...finish espagnole with mirepoix..." },
        },
    };
    try testing.expectEqual(@as(usize, 1), cs.overflowCount());
    try testing.expectEqual(@as(u64, 774), cs.totalTokens());
    try testing.expect(cs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cs.selected);
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!cs.show_overlap);
    try testing.expect(cs.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expectEqual(@as(usize, 2), cs.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    cs.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cs, "");
    try expectRender(testing.allocator, 1, 1, ChunkSplitter{}, "N");
}
