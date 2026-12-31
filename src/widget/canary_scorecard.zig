//! `CanaryScorecard`: canary vs baseline metric comparison (`5xx %`, `p99 ms`,
//! CPU) with automated promote/rollback verdict bar.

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

pub const CanaryMetricVerdict = enum {
    pass,
    warn,
    fail,
};

pub const CanaryDecision = enum {
    promote,
    hold,
    rollback,
};

pub const CanaryMetricRow = struct {
    metric_name: []const u8,
    baseline_val: []const u8,
    canary_val: []const u8,
    delta_label: []const u8 = "+0%",
    weight_pct: u8 = 25,
    verdict: CanaryMetricVerdict = .pass,
};

pub const CanaryScorecard = struct {
    rollout_name: []const u8 = "Canary: order-api v2.9",
    score_pct: u8 = 92,
    pass_threshold_pct: u8 = 85,
    metrics: []const CanaryMetricRow = &.{},
    selected: usize = 0,
    action_requested: ?CanaryDecision = null,
    show_deltas: bool = true,
    show_weights: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No canary metrics configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    hold_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    canary_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdict(self: CanaryScorecard) CanaryDecision {
        for (self.metrics) |m| {
            if (m.verdict == .fail) return .rollback;
        }
        if (self.score_pct >= self.pass_threshold_pct) return .promote;
        return .hold;
    }

    pub fn takeAction(self: *CanaryScorecard) ?CanaryDecision {
        const a = self.action_requested;
        self.action_requested = null;
        return a;
    }

    pub fn handleKey(self: *CanaryScorecard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_deltas = !self.show_deltas;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_weights = !self.show_weights;
            return true;
        }
        if (key.matches('p', .{})) {
            self.action_requested = .promote;
            return true;
        }
        if (key.matches('r', .{})) {
            self.action_requested = .rollback;
            return true;
        }
        const n = self.metrics.len;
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
            self.action_requested = self.verdict();
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CanaryScorecard, event: MouseEvent, area: Rect) bool {
        const n = self.metrics.len;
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
            if (next == cur) self.action_requested = self.verdict();
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CanaryScorecard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.metrics.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pas_st = self.pass_success_style.over(self.style);
        const hld_st = self.hold_warning_style.over(self.style);
        const fl_st = self.fail_danger_style.over(self.style);
        const can_st = self.canary_info_style.over(self.style);
        const dec = self.verdict();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const dec_txt = switch (dec) {
                .promote => " [✓PROMOTE]",
                .hold => " [~HOLD]",
                .rollback => " [✕ROLLBACK]",
            };
            const dec_st = switch (dec) {
                .promote => pas_st,
                .hold => hld_st,
                .rollback => fl_st,
            };
            hdr = rows.right(hdr, dec_txt, 6, dec_st, buf);
            hdr = rows.rightFmt(hdr, 6, " {d}%", .{@min(self.score_pct, 100)}, dec_st, buf);
            rows.cut(hdr, self.rollout_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.metrics[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (m.verdict) {
                .pass => pas_st,
                .warn => hld_st,
                .fail => fl_st,
            };
            const v_tag = switch (m.verdict) {
                .pass => "[✓PASS] ",
                .warn => "[~WARN] ",
                .fail => "[✕FAIL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_weights) {
                rem = rows.rightFmt(rem, 6, " w:{d}%", .{@min(m.weight_pct, 100)}, meta, buf);
            }
            if (self.show_deltas) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{m.delta_label}, v_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}▸{s}", .{ m.baseline_val, m.canary_val }, can_st, buf);

            rem = rows.left(rem, v_tag, v_st, buf);
            rows.cut(
                rem,
                m.metric_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "canary scorecard computes automated verdict and triggers promote or rollback" {
    var cs: CanaryScorecard = .{
        .score_pct = 90,
        .metrics = &.{
            .{ .metric_name = "HTTP 5xx", .baseline_val = "0.12%", .canary_val = "0.11%", .delta_label = "-0.01%", .verdict = .pass },
            .{ .metric_name = "Checkout p99", .baseline_val = "48ms", .canary_val = "51ms", .delta_label = "+3ms", .verdict = .warn },
        },
    };
    try testing.expectEqual(CanaryDecision.promote, cs.verdict());
    try testing.expect(cs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cs.selected);
    try testing.expect(cs.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?CanaryDecision, .promote), cs.takeAction());
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!cs.show_deltas);
    try testing.expect(cs.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!cs.show_weights);
    try testing.expect(cs.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cs.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cs.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cs, "");
    try expectRender(testing.allocator, 1, 1, CanaryScorecard{}, "N");
}
