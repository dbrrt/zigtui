//! `IndentGuides`: scope-indentation overlay previewing tab/space width,
//! mixed-indentation warnings, and active block guide column.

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

pub const IndentKind = enum {
    spaces,
    tabs,
    mixed,
};

pub const IndentLine = struct {
    line_no: u32 = 1,
    depth: u8 = 0,
    mixed: bool = false,
    code: []const u8 = "",
};

pub const IndentGuides = struct {
    title: []const u8 = "Indent Scope",
    indent_width: u8 = 4,
    kind: IndentKind = .spaces,
    active_depth: u8 = 1,
    lines: []const IndentLine = &.{},
    selected: usize = 0,
    show_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lines in scope",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    guide_muted_style: Style = Style.default.withDim(),
    mixed_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    gutter_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn mixedCount(self: IndentGuides) usize {
        var count: usize = 0;
        for (self.lines) |ln| {
            if (ln.mixed) count += 1;
        }
        return count;
    }

    pub fn kindLabel(k: IndentKind) []const u8 {
        return switch (k) {
            .spaces => "spaces",
            .tabs => "tabs",
            .mixed => "mixed",
        };
    }

    pub fn handleKey(self: *IndentGuides, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.show_numbers = !self.show_numbers;
            return true;
        }
        if (key.matches('w', .{})) {
            self.indent_width = switch (self.indent_width) {
                2 => 4,
                4 => 8,
                else => 2,
            };
            return true;
        }
        if (key.is(.left) or key.matches('[', .{})) {
            self.active_depth -|= 1;
            return true;
        }
        if (key.is(.right) or key.matches(']', .{})) {
            self.active_depth = @min(self.active_depth +| 1, 8);
            return true;
        }
        const n = self.lines.len;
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

    pub fn handleMouse(self: *IndentGuides, event: MouseEvent, area: Rect) bool {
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
            const next = @min(top + (event.row - body.y), n - 1);
            self.selected = next;
            self.active_depth = self.lines[next].depth;
            return true;
        }
        return false;
    }

    pub fn render(self: IndentGuides, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_accent_style.over(self.style);
        const gde_st = self.guide_muted_style.over(self.style);
        const mix_st = self.mixed_danger_style.over(self.style);
        const cln_st = self.clean_success_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);

        const width_clamped: u8 = std.math.clamp(self.indent_width, 2, 8);
        const mixed_n = self.mixedCount();
        const guide_col: u32 = if (self.active_depth == 0) 1 else (@as(u32, self.active_depth - 1) * width_clamped) + 1;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (mixed_n > 0 or self.kind == .mixed) {
                hdr = rows.rightFmt(hdr, 6, " [!{d} MIXED] col {d}", .{ mixed_n, guide_col }, mix_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, " [CLEAN] col {d}", .{guide_col}, cln_st, buf);
            }
            var tbuf: [48]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s} ({d} {s})", .{ self.title, width_clamped, kindLabel(self.kind) }) catch self.title;
            rows.cut(hdr, ttxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const pad_spaces = "       ";
        const pad_len: usize = @min(@as(usize, width_clamped - 1), pad_spaces.len);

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
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (ln.mixed) {
                rem = rows.rightFmt(rem, 4, " !TAB", .{}, mix_st, buf);
            }

            if (self.show_numbers) {
                var nbuf: [12]u8 = undefined;
                const ntxt = std.fmt.bufPrint(&nbuf, "{d:>3} ", .{ln.line_no}) catch "  1 ";
                rem = rows.left(rem, ntxt, gut_st, buf);
            }

            const max_d: usize = @min(@as(usize, ln.depth), 6);
            var d: usize = 0;
            while (d < max_d and !rem.isEmpty()) : (d += 1) {
                const is_active_col = (d + 1 == self.active_depth);
                rem = rows.left(
                    rem,
                    if (is_active_col) "├" else "│",
                    if (is_active_col) act_st else gde_st,
                    buf,
                );
                rem = rows.left(rem, pad_spaces[0..pad_len], self.style, buf);
            }

            rows.cut(
                rem,
                ln.code,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "indent guides flags mixed tab indentation and cycles active guide column" {
    var ig: IndentGuides = .{
        .title = "Indent Guides",
        .indent_width = 4,
        .active_depth = 1,
        .lines = &.{
            .{ .line_no = 24, .depth = 0, .code = "pub fn reduceStock(vol_ml: u32) !u32 {" },
            .{ .line_no = 25, .depth = 1, .code = "if (vol_ml > 500) {" },
            .{ .line_no = 26, .depth = 2, .mixed = true, .code = "return vol_ml / 2;" },
            .{ .line_no = 27, .depth = 1, .code = "}" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ig.mixedCount());
    try testing.expect(ig.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(u8, 2), ig.active_depth);
    try testing.expect(ig.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expectEqual(@as(u8, 8), ig.indent_width);
    try testing.expect(ig.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!ig.show_numbers);
    try testing.expect(ig.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ig.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ig.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ig, "");
    try expectRender(testing.allocator, 1, 1, IndentGuides{}, "N");
}
