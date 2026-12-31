//! `StructuralSearch`: AST pattern query and rewrite pane matching metavariables
//! (`$EXPR`, `$ARGS`) across source files with per-site rewrite previews.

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

pub const AstMatch = struct {
    file: []const u8,
    line: u32 = 1,
    matched: []const u8,
    rewritten: []const u8 = "",
    applied: bool = false,
};

pub const StructuralSearch = struct {
    title: []const u8 = "Structural Search",
    pattern: []const u8 = "",
    rewrite: []const u8 = "",
    matches: []const AstMatch = &.{},
    selected: usize = 0,
    rewrite_requested: ?usize = null,
    show_rewrite: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No AST pattern matches",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pattern_info_style: Style = Style.default.withFg(.cyan).withBold(),
    metavar_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    rewrite_success_style: Style = Style.default.withFg(.green),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn appliedCount(self: StructuralSearch) usize {
        var count: usize = 0;
        for (self.matches) |m| {
            if (m.applied) count += 1;
        }
        return count;
    }

    pub fn takeRewrite(self: *StructuralSearch) ?usize {
        const r = self.rewrite_requested;
        self.rewrite_requested = null;
        return r;
    }

    pub fn handleKey(self: *StructuralSearch, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_rewrite = !self.show_rewrite;
            return true;
        }
        const n = self.matches.len;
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
            self.rewrite_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StructuralSearch, event: MouseEvent, area: Rect) bool {
        const n = self.matches.len;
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
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_pat = self.pattern.len > 0 and after_hdr.height > 1;
            const body = rows.below(after_hdr, @intFromBool(has_pat));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.rewrite_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StructuralSearch, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.matches.len;
        if (n == 0 and self.pattern.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const pat_st = self.pattern_info_style.over(self.style);
        const var_st = self.metavar_accent_style.over(self.style);
        const rew_st = self.rewrite_success_style.over(self.style);
        const pnd_st = self.pending_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} rewritten",
                .{ self.appliedCount(), n },
                rew_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_pat = self.pattern.len > 0 and after_hdr.height > 1;
        if (has_pat) {
            var qrow = rows.rowRect(after_hdr, 0);
            qrow = rows.left(qrow, "AST: ", meta, buf);
            if (self.show_rewrite and self.rewrite.len > 0) {
                qrow = rows.left(qrow, self.pattern, pat_st, buf);
                qrow = rows.left(qrow, " => ", meta, buf);
                rows.cut(qrow, self.rewrite, rew_st, buf);
            } else {
                rows.cut(qrow, self.pattern, pat_st, buf);
            }
        }

        const body = rows.below(after_hdr, @intFromBool(has_pat));
        if (body.isEmpty() or n == 0) return;

        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.matches[idx];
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
            rem = rows.left(
                rem,
                if (m.applied) "[✓] " else "[ ] ",
                if (m.applied) rew_st else pnd_st,
                buf,
            );

            var lbuf: [36]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s}:{d} ", .{ m.file, m.line }) catch m.file;
            rem = rows.left(rem, ltxt, var_st, buf);

            if (self.show_rewrite and m.rewritten.len > 0) {
                rem = rows.left(rem, m.matched, self.label_style.over(self.style), buf);
                rem = rows.left(rem, " -> ", meta, buf);
                rows.cut(
                    rem,
                    m.rewritten,
                    if (is_sel) self.selected_style.over(self.style) else rew_st,
                    buf,
                );
            } else {
                rows.cut(
                    rem,
                    m.matched,
                    if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "structural search counts rewritten AST matches and toggles rewrite preview" {
    var ss: StructuralSearch = .{
        .pattern = "@clamp($X, $LO, $HI)",
        .rewrite = "std.math.clamp($X, $LO, $HI)",
        .matches = &.{
            .{ .file = "sauce.zig", .line = 29, .matched = "@clamp(temp, 50, 64)", .rewritten = "std.math.clamp(temp, 50, 64)", .applied = true },
            .{ .file = "stock.zig", .line = 71, .matched = "@clamp(vol, 100, 900)", .rewritten = "std.math.clamp(vol, 100, 900)" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ss.appliedCount());
    try testing.expect(ss.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ss.selected);
    try testing.expect(ss.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ss.takeRewrite());
    try testing.expect(ss.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!ss.show_rewrite);
    try testing.expect(ss.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ss.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ss.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ss, "");
    try expectRender(testing.allocator, 1, 1, StructuralSearch{}, "N");
}
