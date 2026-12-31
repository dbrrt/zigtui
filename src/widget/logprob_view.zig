//! `LogprobView`: token-by-token confidence highlight view paired with a
//! top-K alternative token distribution panel for the cursor token.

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

pub const TokenCandidate = struct {
    token: []const u8,
    logprob: f64,
};

pub const TokenLogprob = struct {
    token: []const u8,
    logprob: f64,
    alternatives: []const TokenCandidate = &.{},
};

pub const LogprobView = struct {
    title: []const u8 = "Token Logprobs",
    tokens: []const TokenLogprob = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No token logprobs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green),
    mid_warning_style: Style = Style.default.withFg(.yellow),
    low_danger_style: Style = Style.default.withFg(.red).withBold(),
    alt_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn probability(lp: f64) f64 {
        if (!std.math.isFinite(lp)) return 0;
        const clamped = std.math.clamp(lp, -20.0, 0.0);
        return std.math.clamp(@exp(clamped), 0.0, 1.0);
    }

    pub fn meanProbability(self: LogprobView) f64 {
        if (self.tokens.len == 0) return 0;
        var sum: f64 = 0;
        for (self.tokens) |t| sum += probability(t.logprob);
        return sum / @as(f64, @floatFromInt(self.tokens.len));
    }

    fn confStyle(self: LogprobView, p: f64) Style {
        if (p >= 0.78) return self.high_success_style.over(self.style);
        if (p >= 0.42) return self.mid_warning_style.over(self.style);
        return self.low_danger_style.over(self.style);
    }

    fn confGlyph(p: f64) []const u8 {
        if (p >= 0.78) return "✓";
        if (p >= 0.42) return "~";
        return "?";
    }

    pub fn handleKey(self: *LogprobView, key: Key) bool {
        const n = self.tokens.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LogprobView, event: MouseEvent, area: Rect) bool {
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
            if (event.row == body.y and body.width > 0) {
                self.selected = @min((@as(usize, event.col - body.x) * n) / @as(usize, body.width), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: LogprobView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tokens.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cur_tok = self.tokens[sel];
        const cur_p = probability(cur_tok.logprob);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var lp_buf: [16]u8 = undefined;
            const clean_lp = if (std.math.isFinite(cur_tok.logprob)) std.math.clamp(cur_tok.logprob, -99.9, 0.0) else 0.0;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} p={d}% lp={s}",
                .{ confGlyph(cur_p), @as(u32, @intFromFloat(@round(cur_p * 100.0))), format.compact(clean_lp, &lp_buf) },
                self.confStyle(cur_p),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: scrolling token strip centered around `sel`.
        var strip = rows.rowRect(body, 0);
        const start_idx: usize = if (sel > 3) sel - 3 else 0;
        var idx: usize = start_idx;
        while (idx < n and strip.width > 1) : (idx += 1) {
            const t = self.tokens[idx];
            const p = probability(t.logprob);
            const is_sel = idx == sel;
            var tbuf: [40]u8 = undefined;
            const chunk = if (is_sel and self.focused)
                std.fmt.bufPrint(&tbuf, "◆[{s}]", .{t.token}) catch t.token
            else if (is_sel)
                std.fmt.bufPrint(&tbuf, "[{s}]", .{t.token}) catch t.token
            else
                t.token;
            const st = if (is_sel and self.focused)
                self.selected_style.over(self.style)
            else
                self.confStyle(p);
            strip = rows.left(strip, chunk, st, buf);
        }

        // Remaining rows: top-K alternatives for `cur_tok`.
        const alt_area = rows.below(body, 1);
        if (alt_area.isEmpty()) return;

        const trk_st = self.track_style.over(self.style);
        const alt_st = self.alt_accent_style.over(self.style);

        if (cur_tok.alternatives.len == 0) {
            var fbuf: [48]u8 = undefined;
            const ftxt = std.fmt.bufPrint(
                &fbuf,
                "  1. \"{s}\"  {d}%",
                .{ cur_tok.token, @as(u32, @intFromFloat(@round(cur_p * 100.0))) },
            ) catch cur_tok.token;
            rows.cut(rows.rowRect(alt_area, 0), ftxt, self.confStyle(cur_p), buf);
            return;
        }

        var r: u16 = 0;
        while (r < alt_area.height and r < cur_tok.alternatives.len) : (r += 1) {
            const cand = cur_tok.alternatives[r];
            const cp = probability(cand.logprob);
            const y = alt_area.y + r;
            const is_top = r == 0;
            const row_st = if (is_top) self.confStyle(cp) else alt_st;

            var rem: Rect = .init(alt_area.x, y, alt_area.width, 1);
            var lbuf: [16]u8 = undefined;
            const clp = if (std.math.isFinite(cand.logprob)) std.math.clamp(cand.logprob, -99.9, 0.0) else 0.0;
            rem = rows.rightFmt(
                rem,
                4,
                "{d:>2}% ({s})",
                .{ @as(u32, @intFromFloat(@round(cp * 100.0))), format.compact(clp, &lbuf) },
                row_st,
                buf,
            );

            var kbuf: [32]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, " {d}. \"{s}\" ", .{ r + 1, cand.token }) catch cand.token;
            rem = rows.left(rem, ktxt, if (is_top) self.label_style.over(self.style) else meta, buf);

            if (rem.width >= 4) {
                const bar_w: u16 = @min(rem.width, 16);
                const filled: u16 = @intFromFloat(@round(cp * @as(f64, @floatFromInt(bar_w))));
                var c: u16 = 0;
                while (c < bar_w) : (c += 1) {
                    _ = buf.setCell(
                        rem.x + c,
                        y,
                        if (c < filled) "█" else "░",
                        if (c < filled) row_st else trk_st,
                    );
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "logprob view converts logprobs to probabilities and renders top-k alternatives" {
    var lpv: LogprobView = .{
        .title = "Token Logprobs",
        .selected = 2,
        .tokens = &.{
            .{ .token = "Simmer ", .logprob = -0.05 },
            .{ .token = "at ", .logprob = -0.02 },
            .{
                .token = "88C",
                .logprob = -0.48,
                .alternatives = &.{
                    .{ .token = "88C", .logprob = -0.48 },
                    .{ .token = "90C", .logprob = -1.35 },
                    .{ .token = "85C", .logprob = -2.20 },
                },
            },
            .{ .token = " gently.", .logprob = -0.09 },
        },
    };
    try testing.expect(LogprobView.probability(-0.05) > 0.94);
    try testing.expect(lpv.meanProbability() > 0.8);
    try testing.expect(lpv.handleKey(.{ .code = .left }));
    try testing.expectEqual(@as(usize, 1), lpv.selected);
    try testing.expect(lpv.handleMouse(.{ .col = 25, .row = 1, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    lpv.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, lpv, "");
    try expectRender(testing.allocator, 1, 1, LogprobView{}, "N");
}
