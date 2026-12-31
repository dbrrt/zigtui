//! `AnalyzerPreview`: full-text search tokenizer pipeline showing raw surface
//! forms, normalized stems, token positions, and dropped stopword markers live.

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

pub const AnalyzedTokenRow = struct {
    surface: []const u8,
    stem: []const u8,
    position: u16 = 0,
    char_span: []const u8 = "0..4",
    stopword_dropped: bool = false,
    synonym_expanded: bool = false,
};

pub const AnalyzerPreview = struct {
    analyzer_name: []const u8 = "Analyzer: culinary_en_stemmer",
    tokens: []const AnalyzedTokenRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_positions: bool = true,
    show_char_spans: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Enter sample text to preview analyzer tokens",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    indexed_success_style: Style = Style.default.withFg(.green),
    synonym_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    dropped_warning_style: Style = Style.default.withFg(.yellow),
    pos_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn indexedTokenCount(self: AnalyzerPreview) usize {
        var count: usize = 0;
        for (self.tokens) |tk| {
            if (!tk.stopword_dropped) count += 1;
        }
        return count;
    }

    pub fn droppedCount(self: AnalyzerPreview) usize {
        return self.tokens.len -| self.indexedTokenCount();
    }

    pub fn takeInspect(self: *AnalyzerPreview) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *AnalyzerPreview, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_positions = !self.show_positions;
            return true;
        }
        if (key.matches('o', .{})) {
            self.show_char_spans = !self.show_char_spans;
            return true;
        }
        const n = self.tokens.len;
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
        if (key.is(.enter)) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AnalyzerPreview, event: MouseEvent, area: Rect) bool {
        const n = self.tokens.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: AnalyzerPreview, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tokens.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const idx_st = self.indexed_success_style.over(self.style);
        const syn_st = self.synonym_accent_style.over(self.style);
        const drp_st = self.dropped_warning_style.over(self.style);
        const pos_st = self.pos_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} kept · {d} stop",
                .{ self.indexedTokenCount(), self.droppedCount() },
                idx_st,
                buf,
            );
            rows.cut(hdr, self.analyzer_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tk = self.tokens[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const row_st = if (tk.stopword_dropped)
                drp_st
            else if (tk.synonym_expanded)
                syn_st
            else
                idx_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_char_spans) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{tk.char_span}, meta, buf);
            }
            if (self.show_positions) {
                rem = rows.rightFmt(rem, 6, " pos:{d}", .{tk.position}, pos_st, buf);
            }

            const tag = if (tk.stopword_dropped)
                "[✕STOP] "
            else if (tk.synonym_expanded)
                "[+SYN]  "
            else
                "[✓TOK]  ";
            rem = rows.left(rem, tag, row_st, buf);

            var tbuf: [56]u8 = undefined;
            const ttxt = if (tk.stopword_dropped)
                std.fmt.bufPrint(&tbuf, "\"{s}\" ▸ (dropped)", .{tk.surface}) catch tk.surface
            else
                std.fmt.bufPrint(&tbuf, "\"{s}\" ▸ {s}", .{ tk.surface, tk.stem }) catch tk.stem;

            rows.cut(
                rem,
                ttxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "analyzer preview counts indexed and stopword tokens and toggles positions" {
    var ap: AnalyzerPreview = .{
        .tokens = &.{
            .{ .surface = "Braising", .stem = "brais", .position = 0, .char_span = "0..8" },
            .{ .surface = "in", .stem = "", .position = 1, .char_span = "9..11", .stopword_dropped = true },
            .{ .surface = "Shallots", .stem = "shallot|allium", .position = 2, .char_span = "12..20", .synonym_expanded = true },
        },
    };
    try testing.expectEqual(@as(usize, 2), ap.indexedTokenCount());
    try testing.expectEqual(@as(usize, 1), ap.droppedCount());
    try testing.expect(ap.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ap.selected);
    try testing.expect(ap.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ap.takeInspect());
    try testing.expect(ap.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!ap.show_positions);
    try testing.expect(ap.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!ap.show_char_spans);
    try testing.expect(ap.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ap.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ap.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ap, "");
    try expectRender(testing.allocator, 1, 1, AnalyzerPreview{}, "E");
}
