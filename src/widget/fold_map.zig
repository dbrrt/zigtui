//! `FoldMap`: hierarchical fold-region sidebar listing foldable code blocks,
//! line spans, collapsed state, and expand/collapse-level actions.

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

pub const FoldRegion = struct {
    label: []const u8,
    start_line: u32 = 1,
    end_line: u32 = 1,
    depth: u8 = 0,
    folded: bool = false,
};

pub const FoldMap = struct {
    title: []const u8 = "Fold Regions",
    regions: []const FoldRegion = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    fold_level_requested: ?u8 = null,
    show_lines: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No foldable regions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    folded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    open_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn foldedCount(self: FoldMap) usize {
        var count: usize = 0;
        for (self.regions) |rg| {
            if (rg.folded) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *FoldMap) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn takeFoldLevel(self: *FoldMap) ?u8 {
        const l = self.fold_level_requested;
        self.fold_level_requested = null;
        return l;
    }

    pub fn handleKey(self: *FoldMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_lines = !self.show_lines;
            return true;
        }
        if (key.matches('M', .{}) or key.matches('c', .{})) {
            self.fold_level_requested = 0;
            return true;
        }
        if (key.matches('R', .{}) or key.matches('o', .{})) {
            self.fold_level_requested = 9;
            return true;
        }
        const n = self.regions.len;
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
        if (key.is(.enter) or key.matches(' ', .{}) or key.matches('z', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FoldMap, event: MouseEvent, area: Rect) bool {
        const n = self.regions.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FoldMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.regions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const fld_st = self.folded_warning_style.over(self.style);
        const opn_st = self.open_info_style.over(self.style);
        const cnt_st = self.count_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} folded",
                .{ self.foldedCount(), n },
                cnt_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const indents = [_][]const u8{ "", "  ", "    ", "      ", "        " };

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rg = self.regions[idx];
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
            if (self.show_lines) {
                const span: u32 = if (rg.end_line >= rg.start_line) (rg.end_line - rg.start_line) +| 1 else 1;
                rem = rows.rightFmt(
                    rem,
                    6,
                    " L{d}..{d} ({d}L)",
                    .{ rg.start_line, rg.end_line, span },
                    meta,
                    buf,
                );
            }

            const d: usize = @min(@as(usize, rg.depth), indents.len - 1);
            if (d > 0) rem = rows.left(rem, indents[d], meta, buf);

            rem = rows.left(
                rem,
                if (rg.folded) "▸ [+] " else "▼ [-] ",
                if (rg.folded) fld_st else opn_st,
                buf,
            );

            rows.cut(
                rem,
                rg.label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fold map counts collapsed blocks and requests toggle and fold-level actions" {
    var fm: FoldMap = .{
        .title = "Folds",
        .regions = &.{
            .{ .label = "pub const Sauce = struct {", .start_line = 10, .end_line = 68, .depth = 0, .folded = false },
            .{ .label = "pub fn whiskEmulsion(...) {", .start_line = 18, .end_line = 42, .depth = 1, .folded = true },
            .{ .label = "while (temp_c > 58.0) {", .start_line = 26, .end_line = 37, .depth = 2, .folded = true },
        },
    };
    try testing.expectEqual(@as(usize, 2), fm.foldedCount());
    try testing.expect(fm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fm.selected);
    try testing.expect(fm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), fm.takeToggle());
    try testing.expect(fm.handleKey(.{ .code = .{ .char = 'M' } }));
    try testing.expectEqual(@as(?u8, 0), fm.takeFoldLevel());
    try testing.expect(fm.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!fm.show_lines);
    try testing.expect(fm.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), fm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fm, "");
    try expectRender(testing.allocator, 1, 1, FoldMap{}, "N");
}
