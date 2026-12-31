//! `CoverageDiffView`: PR patch-coverage gutter view highlighting newly added
//! executable lines that lack test hits against a patch coverage target.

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

pub const PatchLineCoverage = enum {
    covered_added,
    uncovered_added,
    non_exec_added,
    context,
};

pub const CoveragePatchLine = struct {
    line_no: u32,
    code: []const u8,
    hits: u32 = 0,
    status: PatchLineCoverage = .context,
};

pub const CoverageDiffView = struct {
    file_path: []const u8 = "src/module.zig",
    target_pct: u8 = 80,
    lines: []const CoveragePatchLine = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_hit_counts: bool = true,
    show_line_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No patch lines in diff",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    covered_success_style: Style = Style.default.withFg(.green).withBold(),
    missed_danger_style: Style = Style.default.withFg(.red).withBold(),
    nonexec_muted_style: Style = Style.default.withDim(),
    target_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn uncoveredCount(self: CoverageDiffView) usize {
        var count: usize = 0;
        for (self.lines) |ln| {
            if (ln.status == .uncovered_added) count += 1;
        }
        return count;
    }

    pub fn patchCoveragePct(self: CoverageDiffView) u8 {
        var cov: u64 = 0;
        var miss: u64 = 0;
        for (self.lines) |ln| {
            if (ln.status == .covered_added) cov += 1;
            if (ln.status == .uncovered_added) miss += 1;
        }
        const tot = cov + miss;
        if (tot == 0) return 100;
        return @intCast((cov * 100) / tot);
    }

    pub fn takeJump(self: *CoverageDiffView) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *CoverageDiffView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_hit_counts = !self.show_hit_counts;
            return true;
        }
        if (key.matches('n', .{})) {
            self.show_line_numbers = !self.show_line_numbers;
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
        if (key.is(.enter)) {
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CoverageDiffView, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CoverageDiffView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cov_st = self.covered_success_style.over(self.style);
        const mis_st = self.missed_danger_style.over(self.style);
        const nex_st = self.nonexec_muted_style.over(self.style);
        const tgt_st = self.target_info_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);
        const lbl_st = self.label_style.over(self.style);
        const pct = self.patchCoveragePct();
        const goal: u8 = @min(self.target_pct, 100);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "patch {d}%/{d}% · {d} miss",
                .{ pct, goal, self.uncoveredCount() },
                if (pct >= goal) cov_st else mis_st,
                buf,
            );
            rows.cut(hdr, self.file_path, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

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

            var rem: Rect = .init(body.x + 1, y, body.width - 1, 1);
            if (self.show_line_numbers) {
                var nbuf: [12]u8 = undefined;
                const ntxt = std.fmt.bufPrint(&nbuf, " {d:>3} ", .{ln.line_no % 1000}) catch "";
                rem = rows.left(rem, ntxt, gut_st, buf);
            } else {
                rem = rows.left(rem, " ", self.style, buf);
            }

            const badge = switch (ln.status) {
                .covered_added => "+[✓] ",
                .uncovered_added => "+[✕] ",
                .non_exec_added => "+[·] ",
                .context => " [ ] ",
            };
            const bst = switch (ln.status) {
                .covered_added => cov_st,
                .uncovered_added => mis_st,
                .non_exec_added => nex_st,
                .context => gut_st,
            };
            rem = rows.left(rem, badge, bst, buf);

            if (self.show_hit_counts) {
                var hbuf: [14]u8 = undefined;
                const htxt = switch (ln.status) {
                    .covered_added => std.fmt.bufPrint(&hbuf, "{d:>2}x ", .{@min(ln.hits, 99)}) catch "",
                    .uncovered_added => " 0x ",
                    .non_exec_added, .context => "  - ",
                };
                rem = rows.left(rem, htxt, if (ln.status == .covered_added) tgt_st else gut_st, buf);
            }

            const code_st = if (is_sel)
                self.selected_style.over(self.style)
            else switch (ln.status) {
                .covered_added => cov_st,
                .uncovered_added => mis_st,
                .non_exec_added => nex_st,
                .context => lbl_st,
            };
            rows.cut(rem, ln.code, code_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "coverage diff view computes patch coverage percentage and flags missed lines" {
    var cd: CoverageDiffView = .{
        .file_path = "src/sauce.zig",
        .target_pct = 80,
        .lines = &.{
            .{ .line_no = 41, .code = "pub fn clampBrix(x: u16) u16 {", .status = .context },
            .{ .line_no = 42, .code = "    if (x > 90) return 90;", .hits = 0, .status = .uncovered_added },
            .{ .line_no = 43, .code = "    return x;", .hits = 14, .status = .covered_added },
        },
    };
    try testing.expectEqual(@as(usize, 1), cd.uncoveredCount());
    try testing.expectEqual(@as(u8, 50), cd.patchCoveragePct());
    try testing.expect(cd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cd.selected);
    try testing.expect(cd.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cd.takeJump());
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!cd.show_hit_counts);
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!cd.show_line_numbers);
    try testing.expect(cd.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cd, "");
    try expectRender(testing.allocator, 1, 1, CoverageDiffView{}, "N");
}
