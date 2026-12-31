//! `CodeMetricsCard`: language breakdown card tallying code, comment, and blank
//! lines alongside file count, composition bar, and churn sparkline.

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

pub const LangMetrics = struct {
    language: []const u8,
    files: u16 = 0,
    code_lines: u32 = 0,
    comment_lines: u32 = 0,
    blank_lines: u32 = 0,
    churn_samples: []const u16 = &.{},
};

pub const CodeMetricsCard = struct {
    title: []const u8 = "Codebase Metrics",
    languages: []const LangMetrics = &.{},
    selected: usize = 0,
    show_churn: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No source metrics collected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lang_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    code_success_style: Style = Style.default.withFg(.green),
    comment_info_style: Style = Style.default.withFg(.cyan),
    churn_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCodeLines(self: CodeMetricsCard) u64 {
        var sum: u64 = 0;
        for (self.languages) |lg| sum += lg.code_lines;
        return sum;
    }

    pub fn totalFiles(self: CodeMetricsCard) u32 {
        var sum: u32 = 0;
        for (self.languages) |lg| sum += lg.files;
        return sum;
    }

    pub fn handleKey(self: *CodeMetricsCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_churn = !self.show_churn;
            return true;
        }
        const n = self.languages.len;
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

    pub fn handleMouse(self: *CodeMetricsCard, event: MouseEvent, area: Rect) bool {
        const n = self.languages.len;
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

    pub fn render(self: CodeMetricsCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.languages.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const lng_st = self.lang_accent_style.over(self.style);
        const cod_st = self.code_success_style.over(self.style);
        const cmt_st = self.comment_info_style.over(self.style);
        const chn_st = self.churn_warning_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} LOC · {d} files",
                .{ self.totalCodeLines(), self.totalFiles() },
                cod_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const spark = [_][]const u8{ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lg = self.languages[idx];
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

            if (self.show_churn and lg.churn_samples.len > 0 and rem.width > 16) {
                var max_s: u16 = 1;
                for (lg.churn_samples) |sv| {
                    if (sv > max_s) max_s = sv;
                }
                const sw: u16 = @intCast(@min(lg.churn_samples.len, 6));
                const sx: u16 = rem.right() - sw;
                var si: u16 = 0;
                while (si < sw) : (si += 1) {
                    const val: u32 = lg.churn_samples[si];
                    const b_idx: usize = @min((val * 7) / max_s, 7);
                    _ = buf.setCell(sx + si, y, spark[b_idx], chn_st);
                }
                rem = .init(rem.x, y, rem.width - sw - 1, 1);
            }

            rem = rows.rightFmt(
                rem,
                6,
                " {d}c/{d}d {d}f",
                .{ lg.code_lines, lg.comment_lines, lg.files },
                meta,
                buf,
            );

            var lbuf: [20]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<8} ", .{lg.language}) catch lg.language;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else lng_st,
                buf,
            );

            if (rem.width >= 6) {
                const bar_w: u16 = @min(rem.width, 10);
                const total_ln: u64 = @as(u64, lg.code_lines) + @as(u64, lg.comment_lines) + @as(u64, lg.blank_lines);
                const code_cells: u16 = if (total_ln == 0) 0 else @intCast(@min((@as(u64, lg.code_lines) * bar_w) / total_ln, bar_w));
                const cmt_cells: u16 = if (total_ln == 0) 0 else @intCast(@min((@as(u64, lg.comment_lines) * bar_w) / total_ln, bar_w - code_cells));
                var bx: u16 = 0;
                while (bx < bar_w) : (bx += 1) {
                    const glyph = if (bx < code_cells) "█" else if (bx < code_cells + cmt_cells) "▒" else "░";
                    const bst = if (bx < code_cells) cod_st else if (bx < code_cells + cmt_cells) cmt_st else trk_st;
                    _ = buf.setCell(rem.x + bx, y, glyph, bst);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "code metrics card sums LOC and renders language bars and churn sparkline" {
    var cm: CodeMetricsCard = .{
        .languages = &.{
            .{ .language = "Zig", .files = 142, .code_lines = 28400, .comment_lines = 4200, .blank_lines = 3100, .churn_samples = &.{ 3, 5, 8, 6, 9, 7 } },
            .{ .language = "Python", .files = 6, .code_lines = 840, .comment_lines = 120, .blank_lines = 110, .churn_samples = &.{ 1, 2, 1, 3, 2, 1 } },
            .{ .language = "Markdown", .files = 18, .code_lines = 2100, .comment_lines = 0, .blank_lines = 420, .churn_samples = &.{ 2, 4, 6, 5, 4, 8 } },
        },
    };
    try testing.expectEqual(@as(u64, 31340), cm.totalCodeLines());
    try testing.expectEqual(@as(u32, 166), cm.totalFiles());
    try testing.expect(cm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cm.selected);
    try testing.expect(cm.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!cm.show_churn);
    try testing.expect(cm.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cm, "");
    try expectRender(testing.allocator, 1, 1, CodeMetricsCard{}, "N");
}
