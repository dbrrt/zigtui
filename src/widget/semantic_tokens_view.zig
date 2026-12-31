//! `SemanticTokensView`: cursor token inspector listing LSP token type,
//! modifier flags, TextMate scope, and resolved terminal `Style`.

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

pub const SemanticTokenRow = struct {
    lexeme: []const u8,
    lsp_type: []const u8,
    modifiers: []const u8 = "",
    tm_scope: []const u8 = "",
    resolved: []const u8 = "",
};

pub const SemanticTokensView = struct {
    title: []const u8 = "Semantic Tokens",
    tokens: []const SemanticTokenRow = &.{},
    selected: usize = 0,
    copy_requested: ?usize = null,
    show_scopes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No token under cursor",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lexeme_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan).withBold(),
    mod_warning_style: Style = Style.default.withFg(.yellow),
    scope_muted_style: Style = Style.default.withDim(),
    resolved_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeCopy(self: *SemanticTokensView) ?usize {
        const c = self.copy_requested;
        self.copy_requested = null;
        return c;
    }

    pub fn handleKey(self: *SemanticTokensView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_scopes = !self.show_scopes;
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
        if (key.is(.enter) or key.matches('y', .{})) {
            self.copy_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SemanticTokensView, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.copy_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SemanticTokensView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tokens.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const lex_st = self.lexeme_accent_style.over(self.style);
        const typ_st = self.type_info_style.over(self.style);
        const mod_st = self.mod_warning_style.over(self.style);
        const scp_st = self.scope_muted_style.over(self.style);
        const res_st = self.resolved_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} tokens", .{n}, typ_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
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

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (tk.resolved.len > 0) {
                rem = rows.rightFmt(rem, 4, " {s}", .{tk.resolved}, res_st, buf);
            }

            var lbuf: [32]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "`{s}` ", .{tk.lexeme}) catch tk.lexeme;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else lex_st,
                buf,
            );

            var tbuf: [24]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "[{s}] ", .{tk.lsp_type}) catch "";
            rem = rows.left(rem, ttxt, typ_st, buf);

            if (tk.modifiers.len > 0) {
                var mbuf: [28]u8 = undefined;
                const mtxt = std.fmt.bufPrint(&mbuf, "+{s} ", .{tk.modifiers}) catch "";
                rem = rows.left(rem, mtxt, mod_st, buf);
            }

            if (self.show_scopes and tk.tm_scope.len > 0) {
                rows.cut(rem, tk.tm_scope, scp_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "semantic tokens view inspects LSP token modifiers and TextMate scopes" {
    var st: SemanticTokensView = .{
        .tokens = &.{
            .{ .lexeme = "whiskEmulsion", .lsp_type = "function", .modifiers = "decl|pub", .tm_scope = "entity.name.fn.zig", .resolved = "cyan+bold" },
            .{ .lexeme = "temp_c", .lsp_type = "parameter", .modifiers = "readonly", .tm_scope = "variable.param.zig", .resolved = "fg" },
        },
    };
    try testing.expect(st.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), st.selected);
    try testing.expect(st.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), st.takeCopy());
    try testing.expect(st.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!st.show_scopes);
    try testing.expect(st.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), st.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    st.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, st, "");
    try expectRender(testing.allocator, 1, 1, SemanticTokensView{}, "N");
}
