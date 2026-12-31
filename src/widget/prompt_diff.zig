//! `PromptDiff`: side-by-side prompt revision comparison highlighting `{{var}}`
//! template slots, added/removed/modified lines, and token count delta.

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

pub const PromptDiffKind = enum {
    unchanged,
    added,
    removed,
    modified,
};

pub const PromptDiffLine = struct {
    kind: PromptDiffKind = .unchanged,
    before: []const u8 = "",
    after: []const u8 = "",
};

pub const PromptDiff = struct {
    title: []const u8 = "Prompt Diff",
    before_label: []const u8 = "v1",
    after_label: []const u8 = "v2",
    before_tokens: u32 = 0,
    after_tokens: u32 = 0,
    lines: []const PromptDiffLine = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No prompt revisions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    modified_warning_style: Style = Style.default.withFg(.yellow),
    var_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tokenDelta(self: PromptDiff) i64 {
        return @as(i64, self.after_tokens) - @as(i64, self.before_tokens);
    }

    pub fn countVariables(str: []const u8) usize {
        var count: usize = 0;
        var i: usize = 0;
        while (i + 3 < str.len) {
            if (str[i] == '{' and str[i + 1] == '{') {
                if (std.mem.indexOfPos(u8, str, i + 2, "}}")) |end_pos| {
                    if (end_pos > i + 2) count += 1;
                    i = end_pos + 2;
                    continue;
                }
            }
            i += 1;
        }
        return count;
    }

    fn drawTemplateText(rect: Rect, str: []const u8, base_st: Style, var_st: Style, buf: *Buffer) void {
        if (rect.isEmpty()) return;
        var col: u16 = 0;
        var i: usize = 0;
        var in_var = false;
        while (i < str.len and col < rect.width) {
            if (!in_var and i + 1 < str.len and str[i] == '{' and str[i + 1] == '{') {
                in_var = true;
            }
            const cp_len = std.unicode.utf8ByteSequenceLength(str[i]) catch 1;
            const end_i = @min(str.len, i + cp_len);
            const slice = str[i..end_i];
            const st = if (in_var) var_st else base_st;
            // Sanitize control chars or wide bytes via setString clamped to 1 cell when ASCII, or cut fallback.
            if (slice.len == 1 and slice[0] >= 0x20 and slice[0] < 0x7f) {
                _ = buf.setCell(rect.x + col, rect.y, slice, st);
                col += 1;
            } else if (slice.len == 1) {
                _ = buf.setCell(rect.x + col, rect.y, " ", st);
                col += 1;
            } else {
                const next_x = buf.setString(rect.x + col, rect.y, slice, rect.width - col, st);
                if (next_x <= rect.x + col) break;
                col = next_x - rect.x;
            }
            if (in_var and i >= 1 and str[i - 1] == '}' and str[i] == '}') {
                in_var = false;
            }
            i = end_i;
        }
    }

    pub fn handleKey(self: *PromptDiff, key: Key) bool {
        const n = self.lines.len;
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

    pub fn handleMouse(self: *PromptDiff, event: MouseEvent, area: Rect) bool {
        const n = self.lines.len;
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

    pub fn render(self: PromptDiff, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        var vars_after: usize = 0;
        for (self.lines) |ln| vars_after += countVariables(ln.after);
        const td = self.tokenDelta();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const sign: []const u8 = if (td >= 0) "+" else "";
            const td_st = if (td > 0)
                self.modified_warning_style.over(self.style)
            else if (td < 0)
                self.added_success_style.over(self.style)
            else
                meta;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}->{d}tok ({s}{d}) v:{d}",
                .{ self.before_tokens, self.after_tokens, sign, td, vars_after },
                td_st,
                buf,
            );
            var tbuf: [48]u8 = undefined;
            const full_t = std.fmt.bufPrint(
                &tbuf,
                "{s} {s}->{s}",
                .{ self.title, self.before_label, self.after_label },
            ) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const var_st = self.var_accent_style.over(self.style);
        const brd_st = self.border_style.over(self.style);

        const usable_w: u16 = body.width -| 2;
        const left_w: u16 = if (usable_w >= 7) (usable_w - 1) / 2 else usable_w;
        const sep_x: u16 = body.x + 2 + left_w;
        const right_w: u16 = if (usable_w > left_w + 1) usable_w - left_w - 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ln = self.lines[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            const mark: []const u8 = switch (ln.kind) {
                .unchanged => " ",
                .added => "+",
                .removed => "-",
                .modified => "~",
            };
            const kind_st = switch (ln.kind) {
                .unchanged => meta,
                .added => self.added_success_style.over(self.style),
                .removed => self.removed_danger_style.over(self.style),
                .modified => self.modified_warning_style.over(self.style),
            };
            _ = buf.setCell(body.x + 1, y, mark, kind_st);
            if (body.width <= 2) continue;

            const left_st = if (is_sel)
                self.selected_style.over(self.style)
            else switch (ln.kind) {
                .removed => self.removed_danger_style.over(self.style),
                .modified => self.modified_warning_style.over(self.style),
                else => self.label_style.over(self.style),
            };
            const right_st = if (is_sel)
                self.selected_style.over(self.style)
            else switch (ln.kind) {
                .added => self.added_success_style.over(self.style),
                .modified => self.added_success_style.over(self.style),
                else => self.label_style.over(self.style),
            };

            drawTemplateText(.init(body.x + 2, y, left_w, 1), ln.before, left_st, if (is_sel) left_st else var_st, buf);
            if (sep_x < body.right()) {
                _ = buf.setCell(sep_x, y, "│", brd_st);
            }
            if (right_w > 0 and sep_x + 1 < body.right()) {
                drawTemplateText(.init(sep_x + 1, y, right_w, 1), ln.after, right_st, if (is_sel) right_st else var_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "prompt diff highlights template variables and computes token delta" {
    var pd: PromptDiff = .{
        .title = "Sommelier Prompt",
        .before_tokens = 142,
        .after_tokens = 168,
        .lines = &.{
            .{ .kind = .unchanged, .before = "You pair wine for {{dish}}.", .after = "You pair wine for {{dish}}." },
            .{ .kind = .modified, .before = "Pick 2 bottles.", .after = "Pick {{count}} bottles under {{budget}}." },
            .{ .kind = .added, .before = "", .after = "Note {{allergens}} clearly." },
        },
    };
    try testing.expectEqual(@as(i64, 26), pd.tokenDelta());
    try testing.expectEqual(@as(usize, 2), PromptDiff.countVariables(pd.lines[1].after));
    try testing.expect(pd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pd.selected);
    try testing.expect(pd.handleMouse(.{ .col = 8, .row = 2, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    pd.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, pd, "");
    try expectRender(testing.allocator, 1, 1, PromptDiff{}, "N");
}
