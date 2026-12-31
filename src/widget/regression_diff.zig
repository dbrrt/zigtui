//! `RegressionDiff`: evaluation-run comparison table surfacing newly failing
//! regressions, fixed test cases, score deltas, and turn latency shifts.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const RegressionCase = struct {
    name: []const u8,
    base_score: f64 = 0.0,
    cand_score: f64 = 0.0,
    base_ms: u32 = 0,
    cand_ms: u32 = 0,
    base_pass: bool = true,
    cand_pass: bool = true,
};

pub const RegressionDiff = struct {
    title: []const u8 = "Eval Regression Diff",
    baseline_tag: []const u8 = "v1.4",
    candidate_tag: []const u8 = "v1.5",
    cases: []const RegressionCase = &.{},
    selected: usize = 0,
    show_latency: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No eval comparison cases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green).withBold(),
    reg_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_info_style: Style = Style.default.withFg(.cyan),
    latency_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanScore(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn regressionCount(self: RegressionDiff) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (c.base_pass and !c.cand_pass) count += 1;
        }
        return count;
    }

    pub fn improvementCount(self: RegressionDiff) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (!c.base_pass and c.cand_pass) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *RegressionDiff, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_latency = !self.show_latency;
            return true;
        }
        const n = self.cases.len;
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

    pub fn handleMouse(self: *RegressionDiff, event: MouseEvent, area: Rect) bool {
        const n = self.cases.len;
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

    pub fn render(self: RegressionDiff, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.cases.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const regs = self.regressionCount();
        const gains = self.improvementCount();
        const gain_st = self.gain_success_style.over(self.style);
        const reg_st = self.reg_danger_style.over(self.style);
        const info_st = self.neutral_info_style.over(self.style);
        const lat_st = self.latency_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "+{d} fix -{d} reg",
                .{ gains, regs },
                if (regs > 0) reg_st else gain_st,
                buf,
            );
            hdr = rows.left(hdr, self.title, self.header_style.over(self.style), buf);
            if (hdr.width > 6) {
                var tbuf: [40]u8 = undefined;
                const ttxt = std.fmt.bufPrint(&tbuf, " ({s}->{s})", .{ self.baseline_tag, self.candidate_tag }) catch "";
                rows.cut(hdr, ttxt, meta, buf);
            }
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const c = self.cases[idx];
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

            if (self.show_latency) {
                const d_ms: i64 = @as(i64, c.cand_ms) - @as(i64, c.base_ms);
                const sign: []const u8 = if (d_ms > 0) "+" else "";
                rem = rows.rightFmt(
                    rem,
                    4,
                    " {s}{d}ms",
                    .{ sign, d_ms },
                    if (d_ms > 50) lat_st else if (d_ms < -20) gain_st else meta,
                    buf,
                );
            }

            const bs = cleanScore(c.base_score);
            const cs = cleanScore(c.cand_score);
            const delta = cs - bs;
            var dbuf: [16]u8 = undefined;
            const dsign: []const u8 = if (delta >= 0.005) "+" else if (delta <= -0.005) "-" else "=";
            rem = rows.rightFmt(
                rem,
                4,
                " {s}{s}",
                .{ dsign, format.compact(@abs(delta), &dbuf) },
                if (delta >= 0.02) gain_st else if (delta <= -0.02) reg_st else meta,
                buf,
            );

            const status_txt: []const u8 = if (c.base_pass and !c.cand_pass)
                "[✕ REG] "
            else if (!c.base_pass and c.cand_pass)
                "[✓ FIX] "
            else if (c.cand_pass)
                "[✓ OK ] "
            else
                "[✕ ERR] ";

            const status_st = if (c.base_pass and !c.cand_pass)
                reg_st
            else if (!c.base_pass and c.cand_pass)
                gain_st
            else if (c.cand_pass)
                info_st
            else
                reg_st;

            rem = rows.left(rem, status_txt, status_st, buf);
            rows.cut(
                rem,
                c.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "regression diff counts newly failing and newly passing eval cases" {
    var rd: RegressionDiff = .{
        .title = "Eval Regression",
        .cases = &.{
            .{ .name = "allergen_shellfish_flag", .base_score = 0.96, .cand_score = 0.58, .base_ms = 410, .cand_ms = 530, .base_pass = true, .cand_pass = false },
            .{ .name = "sourdough_hydration_math", .base_score = 0.62, .cand_score = 0.94, .base_ms = 390, .cand_ms = 310, .base_pass = false, .cand_pass = true },
            .{ .name = "confit_cure_ratio", .base_score = 0.91, .cand_score = 0.93, .base_ms = 280, .cand_ms = 275, .base_pass = true, .cand_pass = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), rd.regressionCount());
    try testing.expectEqual(@as(usize, 1), rd.improvementCount());
    try testing.expect(rd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rd.selected);
    try testing.expect(rd.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!rd.show_latency);
    try testing.expect(rd.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), rd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rd, "");
    try expectRender(testing.allocator, 1, 1, RegressionDiff{}, "N");
}
