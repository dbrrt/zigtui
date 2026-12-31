//! `AbTestCard`: control vs variant lift confidence-interval chart with sample
//! sizes, p-values, zero-lift baseline, and statistical significance verdict.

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

pub const AbVerdict = enum {
    control,
    winner,
    loser,
    inconclusive,
};

pub const AbVariant = struct {
    name: []const u8,
    visitors: u64 = 0,
    conversions: u64 = 0,
    lift_pct: f64 = 0,
    ci_low_pct: f64 = 0,
    ci_high_pct: f64 = 0,
    p_value: f64 = 1.0,
    is_control: bool = false,
};

pub const AbTestCard = struct {
    title: []const u8 = "A/B Experiment",
    metric_name: []const u8 = "CVR",
    alpha: f64 = 0.05,
    variants: []const AbVariant = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No variants",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    axis_style: Style = Style.default.withDim(),
    win_success_style: Style = Style.default.withFg(.green).withBold(),
    lose_danger_style: Style = Style.default.withFg(.red).withBold(),
    control_info_style: Style = Style.default.withFg(.cyan),
    neutral_muted_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    pub fn conversionRatePct(v: AbVariant) f64 {
        if (v.visitors == 0) return 0;
        const conv = @min(v.conversions, v.visitors);
        return (@as(f64, @floatFromInt(conv)) / @as(f64, @floatFromInt(v.visitors))) * 100.0;
    }

    pub fn verdict(self: AbTestCard, v: AbVariant) AbVerdict {
        if (v.is_control) return .control;
        const sig_alpha = std.math.clamp(clean(self.alpha), 0.0001, 0.5);
        const p = std.math.clamp(clean(v.p_value), 0, 1);
        const lo = @min(clean(v.ci_low_pct), clean(v.ci_high_pct));
        const hi = @max(clean(v.ci_low_pct), clean(v.ci_high_pct));
        if (p <= sig_alpha and lo > 0) return .winner;
        if (p <= sig_alpha and hi < 0) return .loser;
        return .inconclusive;
    }

    fn verdictStyle(self: AbTestCard, vd: AbVerdict) Style {
        return switch (vd) {
            .control => self.control_info_style.over(self.style),
            .winner => self.win_success_style.over(self.style),
            .loser => self.lose_danger_style.over(self.style),
            .inconclusive => self.neutral_muted_style.over(self.style),
        };
    }

    fn verdictTag(vd: AbVerdict) []const u8 {
        return switch (vd) {
            .control => "CTRL",
            .winner => "WIN ",
            .loser => "DROP",
            .inconclusive => "WAIT",
        };
    }

    fn verdictGlyph(vd: AbVerdict) []const u8 {
        return switch (vd) {
            .control => "●",
            .winner => "▲",
            .loser => "▼",
            .inconclusive => "•",
        };
    }

    pub fn handleKey(self: *AbTestCard, key: Key) bool {
        const n = self.variants.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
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

    pub fn handleMouse(self: *AbTestCard, event: MouseEvent, area: Rect) bool {
        const n = self.variants.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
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

    pub fn render(self: AbTestCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.variants.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const sv = self.variants[sel];

        var best_idx: ?usize = null;
        var best_lift: f64 = -1e12;
        var bound: f64 = 5.0;
        for (self.variants, 0..) |v, idx| {
            bound = @max(bound, @abs(clean(v.ci_low_pct)));
            bound = @max(bound, @abs(clean(v.ci_high_pct)));
            bound = @max(bound, @abs(clean(v.lift_pct)));
            if (self.verdict(v) == .winner and clean(v.lift_pct) > best_lift) {
                best_lift = clean(v.lift_pct);
                best_idx = idx;
            }
        }
        bound *= 1.1;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            var pbuf: [20]u8 = undefined;
            var nbuf: [20]u8 = undefined;
            if (best_idx) |wi| {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "WIN:{s} p={s} n={s}",
                    .{
                        self.variants[wi].name,
                        format.compact(std.math.clamp(clean(sv.p_value), 0, 1), &pbuf),
                        format.compact(@floatFromInt(sv.visitors), &nbuf),
                    },
                    self.win_success_style.over(self.style),
                    buf,
                );
            } else {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{s} p={s} n={s}",
                    .{
                        self.metric_name,
                        format.compact(std.math.clamp(clean(sv.p_value), 0, 1), &pbuf),
                        format.compact(@floatFromInt(sv.visitors), &nbuf),
                    },
                    meta,
                    buf,
                );
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const ax_st = self.axis_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const v = self.variants[idx];
            const vd = self.verdict(v);
            const vd_st = self.verdictStyle(vd);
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
            var rbuf: [20]u8 = undefined;
            var lbuf: [20]u8 = undefined;
            const cvr = conversionRatePct(v);
            if (v.is_control) {
                rem = rows.rightFmt(
                    rem,
                    4,
                    "{s}% [{s}]",
                    .{ format.compact(cvr, &rbuf), verdictTag(vd) },
                    vd_st,
                    buf,
                );
            } else {
                const lift = clean(v.lift_pct);
                const sign: []const u8 = if (lift >= 0) "+" else "";
                rem = rows.rightFmt(
                    rem,
                    4,
                    "{s}% {s}{s}% [{s}]",
                    .{
                        format.compact(cvr, &rbuf),
                        sign,
                        format.compact(lift, &lbuf),
                        verdictTag(vd),
                    },
                    vd_st,
                    buf,
                );
            }

            if (rem.width >= 16) {
                const iw: u16 = @min(@as(u16, 15), rem.width / 2);
                const ix = rem.x + rem.width - iw;
                const span_f: f64 = @floatFromInt(iw - 1);
                const zero_x: u16 = ix + (iw / 2);

                var c: u16 = 0;
                while (c < iw) : (c += 1) {
                    _ = buf.setCell(ix + c, y, "·", ax_st);
                }
                _ = buf.setCell(zero_x, y, "│", ax_st);

                const lo = std.math.clamp(@min(clean(v.ci_low_pct), clean(v.ci_high_pct)), -bound, bound);
                const hi = std.math.clamp(@max(clean(v.ci_low_pct), clean(v.ci_high_pct)), -bound, bound);
                const pt = std.math.clamp(clean(v.lift_pct), -bound, bound);

                const lo_col: u16 = ix + @as(u16, @intFromFloat(@round(((lo + bound) / (2.0 * bound)) * span_f)));
                const hi_col: u16 = ix + @as(u16, @intFromFloat(@round(((hi + bound) / (2.0 * bound)) * span_f)));
                const pt_col: u16 = ix + @as(u16, @intFromFloat(@round(((pt + bound) / (2.0 * bound)) * span_f)));

                if (!v.is_control) {
                    var wx = lo_col;
                    while (wx <= hi_col) : (wx += 1) {
                        _ = buf.setCell(wx, y, "─", vd_st);
                    }
                    _ = buf.setCell(lo_col, y, "├", vd_st);
                    _ = buf.setCell(hi_col, y, "┤", vd_st);
                }
                _ = buf.setCell(pt_col, y, verdictGlyph(vd), vd_st);
                rem.width -= iw + 1;
            }

            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, v.name, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ab test card renders lift confidence intervals and winner verdict" {
    var ab: AbTestCard = .{
        .title = "Menu Checkout A/B",
        .variants = &.{
            .{ .name = "Control", .visitors = 4200, .conversions = 210, .is_control = true },
            .{ .name = "1-Tap Pay", .visitors = 4180, .conversions = 259, .lift_pct = 23.9, .ci_low_pct = 8.4, .ci_high_pct = 39.2, .p_value = 0.004 },
            .{ .name = "Upsell Pop", .visitors = 4150, .conversions = 199, .lift_pct = -4.1, .ci_low_pct = -16.5, .ci_high_pct = 8.2, .p_value = 0.42 },
        },
    };
    try testing.expectEqual(AbVerdict.control, ab.verdict(ab.variants[0]));
    try testing.expectEqual(AbVerdict.winner, ab.verdict(ab.variants[1]));
    try testing.expectEqual(AbVerdict.inconclusive, ab.verdict(ab.variants[2]));
    try testing.expect(ab.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ab.selected);
    try testing.expect(ab.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    ab.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ab, "");
    try expectRender(testing.allocator, 1, 1, AbTestCard{}, "N");
}
