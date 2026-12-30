//! `Masonry`: variable-height cards packed into the shortest column, exposing
//! both caller-slice `layout` rects and built-in card rendering.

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

pub const MasonryCard = struct {
    title: []const u8,
    body: []const u8 = "",
    tag: []const u8 = "",
    /// `0` sizes the card to its title row plus body lines.
    height: u16 = 0,
};

pub const Masonry = struct {
    cards: []const MasonryCard = &.{},
    columns: u8 = 2,
    gap: u16 = 1,
    row_gap: u16 = 0,
    selected: usize = 0,
    scroll: u16 = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No cards",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_cols = 8;

    /// Card index activated with Enter or double-click, once.
    pub fn takePicked(self: *Masonry) ?usize {
        return rows.take(&self.picked);
    }

    fn cardHeight(card: MasonryCard) u16 {
        if (card.height > 0) return @min(card.height, 32);
        if (card.body.len == 0) return 1;
        var n: u16 = 1;
        var lines = std.mem.splitScalar(u8, card.body, '\n');
        while (lines.next()) |_| {
            n +|= 1;
            if (n >= 16) break;
        }
        return n;
    }

    fn colCount(self: Masonry, width: u16) usize {
        if (width == 0) return 1;
        const wanted: usize = std.math.clamp(@as(usize, self.columns), 1, max_cols);
        const gap_w: usize = @min(@as(usize, self.gap), 4);
        var cols = wanted;
        while (cols > 1 and cols + (cols - 1) * gap_w > width) : (cols -= 1) {}
        return cols;
    }

    const Slot = struct {
        col_x: u16,
        col_w: u16,
        top: u32,
        height: u16,
    };

    fn slotAt(self: Masonry, area: Rect, target: usize, total_height_out: ?*u32) Slot {
        const cols = self.colCount(area.width);
        const gap_w: u16 = @intCast(@min(@as(usize, self.gap), 4));
        const r_gap: u32 = @min(@as(u32, self.row_gap), 2);
        const total_gaps: u16 = @intCast((cols - 1) * gap_w);
        const usable = area.width -| total_gaps;
        const base_w: u16 = usable / @as(u16, @intCast(cols));
        const extra: usize = usable % @as(u16, @intCast(cols));

        var col_tops = [_]u32{0} ** max_cols;
        var result: Slot = .{ .col_x = area.x, .col_w = base_w, .top = 0, .height = 1 };

        for (self.cards, 0..) |card, idx| {
            var best: usize = 0;
            var c: usize = 1;
            while (c < cols) : (c += 1) {
                if (col_tops[c] < col_tops[best]) best = c;
            }
            var cx: u16 = area.x;
            var k: usize = 0;
            while (k < best) : (k += 1) {
                const kw = base_w + @as(u16, @intFromBool(k < extra));
                cx +|= kw +| gap_w;
            }
            const cw = base_w + @as(u16, @intFromBool(best < extra));
            const ch = cardHeight(card);
            const top = col_tops[best];
            col_tops[best] = top + ch + r_gap;
            if (idx == target) {
                result = .{ .col_x = cx, .col_w = cw, .top = top, .height = ch };
                if (total_height_out == null) return result;
            }
        }
        if (total_height_out) |out| {
            var tallest: u32 = 0;
            for (col_tops[0..cols]) |t| tallest = @max(tallest, t);
            out.* = if (tallest > r_gap and self.cards.len > 0) tallest - r_gap else tallest;
        }
        return result;
    }

    fn clipSlot(slot: Slot, area: Rect, scroll: u32) Rect {
        const view_end = scroll + area.height;
        const card_end = slot.top + slot.height;
        if (card_end <= scroll or slot.top >= view_end or slot.col_w == 0) {
            return .init(slot.col_x, area.y, 0, 0);
        }
        const vis_top = @max(slot.top, scroll);
        const vis_end = @min(card_end, view_end);
        return .init(
            slot.col_x,
            area.y + @as(u16, @intCast(vis_top - scroll)),
            slot.col_w,
            @intCast(vis_end - vis_top),
        );
    }

    /// Packs cards into columns inside `area`, writing visible rects into `out`.
    pub fn layout(self: Masonry, area: Rect, out: []Rect) []Rect {
        const n = @min(self.cards.len, out.len);
        if (area.isEmpty() or n == 0) {
            for (out[0..n]) |*r| r.* = .init(area.x, area.y, 0, 0);
            return out[0..n];
        }
        var total_h: u32 = 0;
        _ = self.slotAt(area, self.cards.len, &total_h);
        const max_scroll = total_h -| area.height;
        const sc: u32 = @min(@as(u32, self.scroll), max_scroll);
        var i: usize = 0;
        while (i < n) : (i += 1) {
            out[i] = clipSlot(self.slotAt(area, i, null), area, sc);
        }
        return out[0..n];
    }

    fn revealSelected(self: *Masonry, area: Rect) void {
        if (self.cards.len == 0 or area.height == 0) return;
        const cur = @min(self.selected, self.cards.len - 1);
        var total_h: u32 = 0;
        const slot = self.slotAt(area, cur, &total_h);
        const max_scroll = total_h -| area.height;
        var sc: u32 = @min(@as(u32, self.scroll), max_scroll);
        if (slot.top < sc) {
            sc = slot.top;
        } else if (slot.top + slot.height > sc + area.height) {
            sc = (slot.top + slot.height) -| area.height;
        }
        self.scroll = @intCast(@min(sc, std.math.maxInt(u16)));
    }

    pub fn handleKey(self: *Masonry, key: Key, area: Rect) bool {
        const n = self.cards.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.picked = cur;
            return true;
        }
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            self.revealSelected(area);
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            self.revealSelected(area);
            return true;
        }
        if (key.is(.home)) {
            self.selected = 0;
            self.revealSelected(area);
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            self.revealSelected(area);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *Masonry, event: MouseEvent, area: Rect) bool {
        const n = self.cards.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        var total_h: u32 = 0;
        _ = self.slotAt(area, n, &total_h);
        const max_scroll: usize = @intCast(total_h -| area.height);
        const cur_scroll: usize = @min(@as(usize, self.scroll), max_scroll);
        if (event.scrolled(cur_scroll, max_scroll)) |to| {
            self.scroll = @intCast(@min(to, std.math.maxInt(u16)));
            return true;
        }
        if (!event.isLeft(.press)) return false;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const rect = clipSlot(self.slotAt(area, i, null), area, @intCast(cur_scroll));
            if (!rect.isEmpty() and rect.contains(event.position())) {
                self.selected = i;
                if (event.clicks == 2) self.picked = i;
                return true;
            }
        }
        return false;
    }

    pub fn render(self: Masonry, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        if (self.cards.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var total_h: u32 = 0;
        _ = self.slotAt(area, self.cards.len, &total_h);
        const max_scroll = total_h -| area.height;
        const sc: u32 = @min(@as(u32, self.scroll), max_scroll);
        const sel = @min(self.selected, self.cards.len - 1);

        for (self.cards, 0..) |card, idx| {
            const slot = self.slotAt(area, idx, null);
            const vis = clipSlot(slot, area, sc);
            if (vis.isEmpty()) continue;

            const current = idx == sel;
            const skip_rows: u32 = sc -| slot.top;
            var lines = std.mem.splitScalar(u8, card.body, '\n');

            var r: u32 = 0;
            while (r < slot.height) : (r += 1) {
                const body_line = if (r == 0) "" else (lines.next() orelse "");
                if (r < skip_rows) continue;
                const y_off: usize = @intCast(r - skip_rows);
                if (y_off >= vis.height) break;

                var row_rect = rows.rowRect(vis, y_off);
                if (r == 0) {
                    const hdr_base = if (current and self.focused)
                        self.selected_style.over(self.style)
                    else
                        self.style;
                    buf.fill(row_rect, " ", hdr_base);
                    const glyph: []const u8 = if (current) "▸ " else "▪ ";
                    row_rect = rows.left(row_rect, glyph, self.tag_accent_style.over(hdr_base), buf);
                    if (card.tag.len > 0) {
                        row_rect = rows.rightFmt(row_rect, 4, "[{s}]", .{card.tag}, self.tag_accent_style.over(hdr_base), buf);
                    }
                    rows.cut(row_rect, card.title, self.title_style.over(hdr_base), buf);
                } else {
                    row_rect = rows.left(row_rect, "│ ", self.border_style.over(self.style), buf);
                    rows.cut(row_rect, body_line, meta, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "masonry packs variable-height cards into shortest column and selects" {
    var m: Masonry = .{
        .columns = 2,
        .gap = 2,
        .cards = &.{
            .{ .title = "Prep", .tag = "3", .body = "broth\ntare" },
            .{ .title = "Bar", .body = "sake" },
            .{ .title = "Pass", .body = "table 4" },
        },
    };
    try expectRender(
        testing.allocator,
        34,
        4,
        m,
        \\▸ Prep       [3]  ▪ Bar
        \\│ broth           │ sake
        \\│ tare            ▪ Pass
        \\                  │ table 4
        ,
    );
    var rects: [3]Rect = undefined;
    const packed_rects = m.layout(.init(0, 0, 34, 4), &rects);
    try testing.expectEqual(@as(u16, 0), packed_rects[0].x);
    try testing.expectEqual(@as(u16, 18), packed_rects[1].x);
    try testing.expectEqual(@as(u16, 18), packed_rects[2].x);
    try testing.expectEqual(@as(u16, 2), packed_rects[2].y);

    const area: Rect = .init(0, 0, 34, 4);
    try testing.expect(m.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), m.selected);
    try testing.expect(m.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), m.takePicked().?);
    try expectRender(testing.allocator, 0, 0, m, "");
    try expectRender(testing.allocator, 1, 1, Masonry{}, "N");
}
