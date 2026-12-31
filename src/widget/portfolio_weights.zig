//! `PortfolioWeights`: target vs actual allocation bars with drift percentages
//! and actionable `BUY` / `TRIM` / `HOLD` rebalance trade hints.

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

pub const RebalanceAction = enum {
    buy,
    trim,
    hold,
};

pub const WeightHolding = struct {
    symbol: []const u8,
    actual_pct: f64,
    target_pct: f64,
};

pub const PortfolioWeights = struct {
    title: []const u8 = "Portfolio Weights",
    drift_band_pct: f64 = 2.0,
    holdings: []const WeightHolding = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No holdings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    actual_accent_style: Style = Style.default.withFg(.cyan),
    buy_success_style: Style = Style.default.withFg(.green).withBold(),
    trim_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_muted_style: Style = Style.default.withDim(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 100) else 0;
    }

    pub fn driftPct(h: WeightHolding) f64 {
        return clean(h.actual_pct) - clean(h.target_pct);
    }

    pub fn actionFor(self: PortfolioWeights, h: WeightHolding) RebalanceAction {
        const band = @max(0.05, if (std.math.isFinite(self.drift_band_pct)) @abs(self.drift_band_pct) else 2.0);
        const d = driftPct(h);
        if (d > band) return .trim;
        if (d < -band) return .buy;
        return .hold;
    }

    fn actionLabel(act: RebalanceAction) []const u8 {
        return switch (act) {
            .buy => "BUY ",
            .trim => "TRIM",
            .hold => "HOLD",
        };
    }

    fn actionStyle(self: PortfolioWeights, act: RebalanceAction) Style {
        return switch (act) {
            .buy => self.buy_success_style.over(self.style),
            .trim => self.trim_warning_style.over(self.style),
            .hold => self.ok_muted_style.over(self.style),
        };
    }

    pub fn handleKey(self: *PortfolioWeights, key: Key) bool {
        const n = self.holdings.len;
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

    pub fn handleMouse(self: *PortfolioWeights, event: MouseEvent, area: Rect) bool {
        const n = self.holdings.len;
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

    pub fn render(self: PortfolioWeights, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.holdings.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        var max_w: f64 = 10.0;
        var total_drift: f64 = 0;
        var trades: usize = 0;
        for (self.holdings) |h| {
            max_w = @max(max_w, @max(clean(h.actual_pct), clean(h.target_pct)));
            total_drift += @abs(driftPct(h)) * 0.5;
            if (self.actionFor(h) != .hold) trades += 1;
        }
        max_w = @min(100.0, max_w * 1.12);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var dbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "drift:{s}% ({d} reb)",
                .{ format.compact(total_drift, &dbuf), trades },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const act_bar_st = self.actual_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const h = self.holdings[idx];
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
            const act = self.actionFor(h);
            const act_st = self.actionStyle(act);
            const d = driftPct(h);
            const sign: []const u8 = if (d >= 0) "+" else "";

            var abuf: [16]u8 = undefined;
            var tbuf: [16]u8 = undefined;
            var dbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s}/{s}% {s}{s}% {s}",
                .{
                    format.compact(clean(h.actual_pct), &abuf),
                    format.compact(clean(h.target_pct), &tbuf),
                    sign,
                    format.compact(d, &dbuf),
                    actionLabel(act),
                },
                act_st,
                buf,
            );

            if (rem.width >= 15) {
                const bw: u16 = @min(@as(u16, 12), rem.width / 2);
                const bx = rem.x + rem.width - bw;
                const fill_n: u16 = @intFromFloat(@round(std.math.clamp(clean(h.actual_pct) / max_w, 0, 1) * @as(f64, @floatFromInt(bw))));
                const tick_col: u16 = @intFromFloat(@round(std.math.clamp(clean(h.target_pct) / max_w, 0, 1) * @as(f64, @floatFromInt(bw - 1))));

                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    if (c == tick_col) {
                        _ = buf.setCell(bx + c, y, "│", self.header_style.over(self.style));
                    } else if (c < fill_n) {
                        _ = buf.setCell(bx + c, y, "█", act_bar_st);
                    } else {
                        _ = buf.setCell(bx + c, y, "░", trk_st);
                    }
                }
                rem.width -= bw + 1;
            }

            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, h.symbol, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "portfolio weights renders drift bars and rebalance hints" {
    var pw: PortfolioWeights = .{
        .title = "Pantry Allocation",
        .drift_band_pct = 2.0,
        .holdings = &.{
            .{ .symbol = "WHEAT", .actual_pct = 34.5, .target_pct = 30.0 },
            .{ .symbol = "COCOA", .actual_pct = 21.0, .target_pct = 25.0 },
            .{ .symbol = "OLIVE", .actual_pct = 24.5, .target_pct = 25.0 },
            .{ .symbol = "SUGAR", .actual_pct = 20.0, .target_pct = 20.0 },
        },
    };
    try testing.expectEqual(RebalanceAction.trim, pw.actionFor(pw.holdings[0]));
    try testing.expectEqual(RebalanceAction.buy, pw.actionFor(pw.holdings[1]));
    try testing.expectEqual(RebalanceAction.hold, pw.actionFor(pw.holdings[2]));
    try testing.expect(pw.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pw.selected);
    try testing.expect(pw.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    pw.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, pw, "");
    try expectRender(testing.allocator, 1, 1, PortfolioWeights{}, "N");
}
