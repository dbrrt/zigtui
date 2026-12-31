//! `SystemPromptCard`: collapsible system-instruction card displaying role tags,
//! token count, content hash, and a quick-lock toggle.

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

pub const SystemPromptCard = struct {
    title: []const u8 = "System Prompt",
    role_tags: []const []const u8 = &.{},
    token_count: u32 = 0,
    hash: []const u8 = "0000000",
    lines: []const []const u8 = &.{},
    collapsed: bool = false,
    locked: bool = false,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No system instructions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    lock_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unlock_success_style: Style = Style.default.withFg(.green),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *SystemPromptCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.locked = !self.locked;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{}) or key.matches('c', .{})) {
            self.collapsed = !self.collapsed;
            return true;
        }
        const n = self.lines.len;
        if (self.collapsed or n == 0) return false;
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

    pub fn handleMouse(self: *SystemPromptCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.lines.len;
        if (event.action == .scroll_up and !self.collapsed and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down and !self.collapsed and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            if (has_hdr and event.row == area.y) {
                if (area.width >= 10 and event.col + 7 >= area.right()) {
                    self.locked = !self.locked;
                } else {
                    self.collapsed = !self.collapsed;
                }
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            if (self.collapsed) {
                self.collapsed = false;
                return true;
            }
            const tag_rows: u16 = @intFromBool(self.role_tags.len > 0 and body.height > 1);
            const list_area = rows.below(body, tag_rows);
            if (n > 0 and list_area.contains(event.position())) {
                const cur: usize = @min(self.selected, n - 1);
                const vis: usize = list_area.height;
                const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                self.selected = @min(top + (event.row - list_area.y), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: SystemPromptCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0 and self.role_tags.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const lock_badge: []const u8 = if (self.locked) "[LOCK]" else "[OPEN]";
        const lock_st = if (self.locked)
            self.lock_warning_style.over(self.style)
        else
            self.unlock_success_style.over(self.style);
        const fold_glyph: []const u8 = if (self.collapsed) "▸" else "▼";

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, lock_badge, 4, lock_st, buf);
            const short_hash = self.hash[0..@min(self.hash.len, 7)];
            hdr = rows.rightFmt(hdr, 6, "{d}tok #{s} ", .{ self.token_count, short_hash }, meta, buf);
            var tbuf: [56]u8 = undefined;
            const focus_mark: []const u8 = if (self.focused) "◆" else " ";
            const full_t = std.fmt.bufPrint(&tbuf, "{s}{s} {s}", .{ focus_mark, fold_glyph, self.title }) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        if (self.collapsed) {
            var cbuf: [72]u8 = undefined;
            const ctxt = std.fmt.bufPrint(
                &cbuf,
                "{s}▸ [{d} lines collapsed] {s} {d}tok",
                .{ if (!has_hdr and self.focused) "◆" else " ", n, lock_badge, self.token_count },
            ) catch "▸ [collapsed]";
            rows.cut(rows.rowRect(body, 0), ctxt, meta, buf);
            return;
        }

        var row_off: u16 = 0;
        if (self.role_tags.len > 0 and body.height > 1) {
            var trect = rows.rowRect(body, 0);
            const tag_st = self.tag_accent_style.over(self.style);
            trect = rows.left(trect, "  roles: ", meta, buf);
            for (self.role_tags) |tg| {
                if (trect.width < 3) break;
                var pbuf: [32]u8 = undefined;
                const pill = std.fmt.bufPrint(&pbuf, "[{s}] ", .{tg}) catch tg;
                trect = rows.left(trect, pill, tag_st, buf);
            }
            row_off = 1;
        }

        const list_area = rows.below(body, row_off);
        if (list_area.isEmpty() or n == 0) return;

        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const brd_st = self.border_style.over(self.style);

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else "│",
                if (is_sel) self.selected_style.over(self.style) else brd_st,
            );
            if (list_area.width <= 2) continue;

            rows.cut(
                .init(list_area.x + 2, y, list_area.width - 2, 1),
                self.lines[idx],
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "system prompt card toggles collapse and lock and navigates instruction lines" {
    var spc: SystemPromptCard = .{
        .title = "Executive Chef System",
        .role_tags = &.{ "chef", "allergen-safe", "metric" },
        .token_count = 384,
        .hash = "a94c2f1",
        .lines = &.{
            "You are an executive pastry chef.",
            "Report all weights in grams and temperatures in Celsius.",
            "Always flag tree-nut, dairy, and gluten allergens.",
        },
    };
    try testing.expect(spc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), spc.selected);
    try testing.expect(spc.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(spc.locked);
    try testing.expect(spc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(spc.collapsed);
    try testing.expect(spc.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 50, 6)));
    try testing.expect(!spc.collapsed);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 6));
    defer buf.deinit();
    spc.render(.init(0, 0, 50, 6), &buf);
    try expectRender(testing.allocator, 0, 0, spc, "");
    try expectRender(testing.allocator, 1, 1, SystemPromptCard{}, "N");
}
