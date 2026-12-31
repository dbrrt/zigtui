//! `ContextWindowMap`: proportional block map of an LLM context window
//! (`system`, `memory`, `RAG`, `tools`, `history`, and remaining `headroom`).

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

pub const ContextSegmentKind = enum {
    system,
    memory,
    rag,
    tools,
    history,
};

pub const ContextSegment = struct {
    kind: ContextSegmentKind = .system,
    label: []const u8,
    tokens: u32,
};

pub const ContextWindowMap = struct {
    title: []const u8 = "Context Window",
    capacity_tokens: u32 = 128_000,
    segments: []const ContextSegment = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No context segments",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    system_info_style: Style = Style.default.withFg(.cyan).withBold(),
    memory_accent_style: Style = Style.default.withFg(.magenta),
    rag_success_style: Style = Style.default.withFg(.green),
    tools_danger_style: Style = Style.default.withFg(.red),
    history_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn usedTokens(self: ContextWindowMap) u64 {
        var total: u64 = 0;
        for (self.segments) |seg| total += seg.tokens;
        return total;
    }

    pub fn headroomTokens(self: ContextWindowMap) u64 {
        const used = self.usedTokens();
        const cap: u64 = @max(@as(u64, 1), self.capacity_tokens);
        return if (cap > used) cap - used else 0;
    }

    fn kindGlyph(k: ContextSegmentKind) []const u8 {
        return switch (k) {
            .system => "█",
            .memory => "▓",
            .rag => "▒",
            .tools => "■",
            .history => "▪",
        };
    }

    fn kindStyle(self: ContextWindowMap, k: ContextSegmentKind) Style {
        return switch (k) {
            .system => self.system_info_style.over(self.style),
            .memory => self.memory_accent_style.over(self.style),
            .rag => self.rag_success_style.over(self.style),
            .tools => self.tools_danger_style.over(self.style),
            .history => self.history_warning_style.over(self.style),
        };
    }

    pub fn handleKey(self: *ContextWindowMap, key: Key) bool {
        const n = self.segments.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ContextWindowMap, event: MouseEvent, area: Rect) bool {
        const n = self.segments.len;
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
            if (event.row == body.y and body.width > 0) {
                self.selected = @min((@as(usize, event.col - body.x) * n) / @as(usize, body.width), n - 1);
                return true;
            }
            const list_area = rows.below(body, 1);
            if (list_area.contains(event.position())) {
                const vis: usize = list_area.height;
                const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                self.selected = @min(top + (event.row - list_area.y), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: ContextWindowMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.segments.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const used = self.usedTokens();
        const cap: u64 = @max(@as(u64, 1), @max(@as(u64, self.capacity_tokens), used));
        const pct: u64 = @min(@as(u64, 100), (used * 100) / cap);
        const free = self.headroomTokens();
        const sel: usize = @min(self.selected, n - 1);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const hdr_st = if (pct >= 90)
                self.tools_danger_style.over(self.style)
            else if (pct >= 75)
                self.history_warning_style.over(self.style)
            else
                self.rag_success_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}k/{d}k ({d}%) +{d}k",
                .{ used / 1000, cap / 1000, pct, free / 1000 },
                hdr_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: proportional block map bar across `body.width`.
        const bar_y = body.y;
        const trk_st = self.track_style.over(self.style);
        var col: u16 = 0;
        while (col < body.width) : (col += 1) {
            _ = buf.setCell(body.x + col, bar_y, "░", trk_st);
        }
        var cursor_x: u16 = 0;
        for (self.segments, 0..) |seg, idx| {
            if (seg.tokens == 0 or cursor_x >= body.width) continue;
            const raw_w: u64 = (@as(u64, seg.tokens) * @as(u64, body.width) + cap / 2) / cap;
            const w: u16 = @intCast(@min(@as(u64, body.width - cursor_x), @max(@as(u64, 1), raw_w)));
            const is_sel = (idx == sel) and self.focused;
            const st = if (is_sel) self.selected_style.over(self.style) else self.kindStyle(seg.kind);
            const gl = if (is_sel and w == 1) "◆" else kindGlyph(seg.kind);
            var c: u16 = 0;
            while (c < w and cursor_x + c < body.width) : (c += 1) {
                _ = buf.setCell(body.x + cursor_x + c, bar_y, gl, st);
            }
            cursor_x += w;
        }

        const list_area = rows.below(body, 1);
        if (list_area.isEmpty()) return;

        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const seg = self.segments[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 1) continue;

            const k_st = self.kindStyle(seg.kind);
            _ = buf.setCell(list_area.x + 1, y, kindGlyph(seg.kind), k_st);
            if (list_area.width <= 3) continue;

            var rem: Rect = .init(list_area.x + 3, y, list_area.width - 3, 1);
            const seg_pct: u64 = (@as(u64, seg.tokens) * 100) / cap;
            rem = rows.rightFmt(rem, 6, "{d} ({d}%)", .{ seg.tokens, seg_pct }, k_st, buf);
            rows.cut(
                rem,
                seg.label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "context window map computes used and headroom tokens and renders segments" {
    var cwm: ContextWindowMap = .{
        .title = "Context Window",
        .capacity_tokens = 32_000,
        .segments = &.{
            .{ .kind = .system, .label = "System", .tokens = 2_400 },
            .{ .kind = .memory, .label = "Memory", .tokens = 3_600 },
            .{ .kind = .rag, .label = "Recipe RAG", .tokens = 9_200 },
            .{ .kind = .history, .label = "Chat History", .tokens = 6_800 },
        },
    };
    try testing.expectEqual(@as(u64, 22_000), cwm.usedTokens());
    try testing.expectEqual(@as(u64, 10_000), cwm.headroomTokens());
    try testing.expect(cwm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cwm.selected);
    try testing.expect(cwm.handleMouse(.{ .col = 10, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 7));
    defer buf.deinit();
    cwm.render(.init(0, 0, 48, 7), &buf);
    try expectRender(testing.allocator, 0, 0, cwm, "");
    try expectRender(testing.allocator, 1, 1, ContextWindowMap{}, "N");
}
