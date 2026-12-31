//! `SpellcheckList`: identifier-aware prose and comment typo list splitting
//! camelCase/snake_case subwords with replace, dictionary, and ignore actions.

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

pub const SpellAction = enum {
    replace,
    add_dict,
    ignore,
};

pub const SpellTypo = struct {
    token: []const u8,
    subword: []const u8 = "",
    suggestion: []const u8 = "",
    file: []const u8 = "",
    line: u32 = 1,
};

pub const SpellDecision = struct {
    index: usize,
    action: SpellAction,
};

pub const SpellcheckList = struct {
    title: []const u8 = "Identifier Spellcheck",
    typos: []const SpellTypo = &.{},
    selected: usize = 0,
    decision_requested: ?SpellDecision = null,
    show_subword: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No spelling issues detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    typo_danger_style: Style = Style.default.withFg(.red).withBold(),
    subword_warning_style: Style = Style.default.withFg(.yellow),
    suggest_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeDecision(self: *SpellcheckList) ?SpellDecision {
        const d = self.decision_requested;
        self.decision_requested = null;
        return d;
    }

    pub fn handleKey(self: *SpellcheckList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_subword = !self.show_subword;
            return true;
        }
        const n = self.typos.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.decision_requested = .{ .index = cur, .action = .replace };
            return true;
        }
        if (key.matches('a', .{})) {
            self.decision_requested = .{ .index = cur, .action = .add_dict };
            return true;
        }
        if (key.matches('i', .{})) {
            self.decision_requested = .{ .index = cur, .action = .ignore };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SpellcheckList, event: MouseEvent, area: Rect) bool {
        const n = self.typos.len;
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
            if (next == cur) self.decision_requested = .{ .index = cur, .action = .replace };
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SpellcheckList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.typos.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const typ_st = self.typo_danger_style.over(self.style);
        const sub_st = self.subword_warning_style.over(self.style);
        const sug_st = self.suggest_success_style.over(self.style);
        const loc_st = self.loc_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} typos [r]ep [a]dd [i]gn", .{n}, sub_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tp = self.typos[idx];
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
            if (tp.file.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}:{d}", .{ tp.file, tp.line }, loc_st, buf);
            }

            rem = rows.left(
                rem,
                tp.token,
                if (is_sel) self.selected_style.over(self.style) else typ_st,
                buf,
            );

            if (self.show_subword and tp.subword.len > 0) {
                var wbuf: [32]u8 = undefined;
                const wtxt = std.fmt.bufPrint(&wbuf, " [{s}]", .{tp.subword}) catch "";
                rem = rows.left(rem, wtxt, sub_st, buf);
            }

            if (tp.suggestion.len > 0) {
                rem = rows.left(rem, " -> ", meta, buf);
                rows.cut(rem, tp.suggestion, sug_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "spellcheck list splits camelCase subwords and dispatches dictionary actions" {
    var sl: SpellcheckList = .{
        .typos = &.{
            .{ .token = "calcHolandaiseTemp", .subword = "Holandaise", .suggestion = "Hollandaise", .file = "sauce.zig", .line = 19 },
            .{ .token = "mirepiox_grams", .subword = "mirepiox", .suggestion = "mirepoix", .file = "stock.zig", .line = 44 },
        },
    };
    try testing.expect(sl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sl.selected);
    try testing.expect(sl.handleKey(.{ .code = .{ .char = 'a' } }));
    const dec = sl.takeDecision().?;
    try testing.expectEqual(@as(usize, 1), dec.index);
    try testing.expectEqual(SpellAction.add_dict, dec.action);
    try testing.expect(sl.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!sl.show_subword);
    try testing.expect(sl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sl, "");
    try expectRender(testing.allocator, 1, 1, SpellcheckList{}, "N");
}
