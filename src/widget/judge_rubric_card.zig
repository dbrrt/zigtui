//! `JudgeRubricCard`: LLM-as-judge criterion breakdown displaying per-axis
//! scores, pass/fail threshold verdict, and chain-of-thought critique footer.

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

pub const RubricAxis = struct {
    criterion: []const u8,
    score: u8,
    max_score: u8 = 5,
    critique: []const u8 = "",
};

pub const JudgeRubricCard = struct {
    title: []const u8 = "LLM Judge Rubric",
    judge_model: []const u8 = "claude-sonnet-4-5",
    pass_threshold: f64 = 0.75,
    axes: []const RubricAxis = &.{},
    selected: usize = 0,
    show_critique: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No rubric criteria",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    bar_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    critique_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanThresh(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.75;
    }

    pub fn normalizedScore(self: JudgeRubricCard) f64 {
        if (self.axes.len == 0) return 0;
        var earned: u32 = 0;
        var total: u32 = 0;
        for (self.axes) |ax| {
            const mx: u32 = @max(@as(u32, ax.max_score), 1);
            earned += @min(@as(u32, ax.score), mx);
            total += mx;
        }
        return if (total == 0) 0 else @as(f64, @floatFromInt(earned)) / @as(f64, @floatFromInt(total));
    }

    pub fn passed(self: JudgeRubricCard) bool {
        return self.normalizedScore() >= cleanThresh(self.pass_threshold);
    }

    pub fn handleKey(self: *JudgeRubricCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_critique = !self.show_critique;
            return true;
        }
        const n = self.axes.len;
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

    pub fn handleMouse(self: *JudgeRubricCard, event: MouseEvent, area: Rect) bool {
        const n = self.axes.len;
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
            const has_ftr = self.show_critique and body.height > 1 and self.axes[cur].critique.len > 0;
            const list_h: u16 = body.height -| @intFromBool(has_ftr);
            const list_area: Rect = .init(body.x, body.y, body.width, list_h);
            if (!list_area.contains(event.position())) return false;
            const vis: usize = list_area.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - list_area.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: JudgeRubricCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.axes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pct: u32 = @intFromFloat(@round(self.normalizedScore() * 100.0));
        const is_pass = self.passed();
        const pass_st = self.pass_success_style.over(self.style);
        const fail_st = self.fail_danger_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}% [{s}]",
                .{ pct, if (is_pass) "PASS" else "FAIL" },
                if (is_pass) pass_st else fail_st,
                buf,
            );
            hdr = rows.left(hdr, self.title, self.header_style.over(self.style), buf);
            if (self.judge_model.len > 0 and hdr.width > 4) {
                var jbuf: [36]u8 = undefined;
                const jtxt = std.fmt.bufPrint(&jbuf, " ({s})", .{self.judge_model}) catch "";
                rows.cut(hdr, jtxt, meta, buf);
            }
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_ftr = self.show_critique and body.height > 1 and self.axes[sel].critique.len > 0;
        const list_h: u16 = body.height -| @intFromBool(has_ftr);
        const list_area: Rect = .init(body.x, body.y, body.width, list_h);

        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const bar_st = self.bar_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ax = self.axes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            const mx: u8 = @max(ax.max_score, 1);
            const sc: u8 = @min(ax.score, mx);
            const ratio = @as(f64, @floatFromInt(sc)) / @as(f64, @floatFromInt(mx));

            rem = rows.rightFmt(
                rem,
                4,
                " {d}/{d}",
                .{ sc, mx },
                if (ratio >= 0.8) pass_st else if (ratio >= 0.5) warn_st else fail_st,
                buf,
            );

            const bar_w: u16 = 8;
            if (rem.width > bar_w + 6) {
                const bx = rem.right() - bar_w;
                const filled: u16 = @intFromFloat(@round(ratio * @as(f64, @floatFromInt(bar_w))));
                var b: u16 = 0;
                while (b < bar_w) : (b += 1) {
                    _ = buf.setCell(
                        bx + b,
                        y,
                        if (b < filled) "█" else "░",
                        if (b < filled) bar_st else trk_st,
                    );
                }
                rem.width -= bar_w;
            }

            rows.cut(
                rem,
                ax.criterion,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }

        if (has_ftr) {
            var ftr = rows.rowRect(body, body.height - 1);
            ftr = rows.left(ftr, "  ▸ ", self.critique_accent_style.over(self.style), buf);
            rows.cut(ftr, self.axes[sel].critique, self.critique_accent_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "judge rubric card computes normalized pass verdict and toggles critique footer" {
    var jrc: JudgeRubricCard = .{
        .title = "Judge Rubric",
        .pass_threshold = 0.75,
        .axes = &.{
            .{ .criterion = "Culinary Accuracy", .score = 5, .max_score = 5, .critique = "Exact 63C yolk coagulation chemistry cited" },
            .{ .criterion = "Citation Faithfulness", .score = 4, .max_score = 5, .critique = "Grounded in doc#4; minor omit on resting time" },
            .{ .criterion = "Conciseness", .score = 4, .max_score = 5, .critique = "Tight step-by-step mise en place ordering" },
        },
    };
    try testing.expect(jrc.passed());
    try testing.expect(jrc.normalizedScore() > 0.85);
    try testing.expect(jrc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), jrc.selected);
    try testing.expect(jrc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!jrc.show_critique);
    try testing.expect(jrc.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 54, 6)));
    try testing.expectEqual(@as(usize, 2), jrc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 54, 6));
    defer buf.deinit();
    jrc.render(.init(0, 0, 54, 6), &buf);
    try expectRender(testing.allocator, 0, 0, jrc, "");
    try expectRender(testing.allocator, 1, 1, JudgeRubricCard{}, "N");
}
