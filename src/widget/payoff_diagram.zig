//! `PayoffDiagram`: multi-leg options P&L curve at expiry and `T+0` with `$0`
//! breakeven baseline, underlying spot line, and interactive price cursor.

const canvas = @import("canvas.zig");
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

pub const OptionKind = enum {
    call,
    put,
};

pub const OptionLeg = struct {
    kind: OptionKind = .call,
    strike: f64,
    premium: f64,
    /// Positive for long contracts, negative for short/written contracts.
    quantity: f64 = 1.0,
};

pub const PayoffDiagram = struct {
    title: []const u8 = "Options Payoff",
    legs: []const OptionLeg = &.{},
    spot_price: f64 = 100.0,
    /// Smooth extrinsic `T+0` time-value scale (`0` hides `T+0` curve).
    extrinsic_scale: f64 = 0.35,
    selected_step: usize = 16,
    show_header: bool = true,
    empty_text: []const u8 = "No legs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    profit_success_style: Style = Style.default.withFg(.green).withBold(),
    loss_danger_style: Style = Style.default.withFg(.red).withBold(),
    t0_info_style: Style = Style.default.withFg(.cyan),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const sample_steps: usize = 33;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn expiryPnl(self: PayoffDiagram, price: f64) f64 {
        const s = clean(price);
        var total: f64 = 0;
        for (self.legs) |leg| {
            const k = clean(leg.strike);
            const prem = clean(leg.premium);
            const qty = clean(leg.quantity);
            const intrinsic = switch (leg.kind) {
                .call => @max(0.0, s - k),
                .put => @max(0.0, k - s),
            };
            total += qty * (intrinsic - prem);
        }
        return total;
    }

    fn t0Pnl(self: PayoffDiagram, price: f64, width_scale: f64) f64 {
        const base = self.expiryPnl(price);
        const ext = if (std.math.isFinite(self.extrinsic_scale)) std.math.clamp(self.extrinsic_scale, 0, 2.0) else 0;
        if (ext <= 1e-6) return base;
        const s = clean(price);
        const sigma = @max(1.0, width_scale * 0.14);
        var bonus: f64 = 0;
        for (self.legs) |leg| {
            const dist = (s - clean(leg.strike)) / sigma;
            const bell = @exp(-0.5 * dist * dist);
            bonus += clean(leg.quantity) * @abs(clean(leg.premium)) * ext * bell;
        }
        return base + bonus;
    }

    fn priceRange(self: PayoffDiagram) [2]f64 {
        var lo = if (std.math.isFinite(self.spot_price) and self.spot_price > 0) clean(self.spot_price) else 100.0;
        var hi = lo;
        for (self.legs) |leg| {
            const k = @max(0.0, clean(leg.strike));
            lo = @min(lo, k);
            hi = @max(hi, k);
        }
        const pad = @max(10.0, @max(hi - lo, @abs(hi) * 0.25) * 0.45);
        return .{ @max(0.0, lo - pad), hi + pad };
    }

    pub fn handleKey(self: *PayoffDiagram, key: Key) bool {
        if (!self.focused or self.legs.len == 0) return false;
        const cur = @min(self.selected_step, sample_steps - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_step = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_step = @min(cur + 1, sample_steps - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PayoffDiagram, event: MouseEvent, area: Rect) bool {
        if (self.legs.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const rel: usize = event.col - area.x;
        self.selected_step = @min((rel * sample_steps) / @as(usize, area.width), sample_steps - 1);
        return true;
    }

    pub fn render(self: PayoffDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.legs.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const bounds = self.priceRange();
        const p_lo = bounds[0];
        const p_hi = @max(p_lo + 1.0, bounds[1]);
        const p_span = p_hi - p_lo;

        var exp_vals: [sample_steps]f64 = undefined;
        var t0_vals: [sample_steps]f64 = undefined;
        var y_lo: f64 = 0;
        var y_hi: f64 = 0;
        for (0..sample_steps) |si| {
            const px = p_lo + (@as(f64, @floatFromInt(si)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
            const ev = self.expiryPnl(px);
            const tv = self.t0Pnl(px, p_span);
            exp_vals[si] = ev;
            t0_vals[si] = tv;
            y_lo = @min(y_lo, @min(ev, tv));
            y_hi = @max(y_hi, @max(ev, tv));
        }
        const y_pad = @max(1.0, (y_hi - y_lo) * 0.1);
        y_lo -= y_pad;
        y_hi += y_pad;

        const sel = @min(self.selected_step, sample_steps - 1);
        const sel_p = p_lo + (@as(f64, @floatFromInt(sel)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
        const sel_pnl = exp_vals[sel];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var sbuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "S={s} P&L={s}{s}",
                .{
                    format.compact(sel_p, &sbuf),
                    if (sel_pnl >= 0) "+" else "",
                    format.compact(sel_pnl, &vbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ p_lo, p_hi };
        dots.y_bounds = .{ y_lo, y_hi };

        // $0 breakeven baseline and underlying spot vertical line.
        dots.style = self.axis_style.over(self.style);
        dots.line(p_lo, 0, p_hi, 0);
        const spot = std.math.clamp(clean(self.spot_price), p_lo, p_hi);
        dots.line(spot, y_lo, spot, y_hi);

        // Pre-expiry T+0 curve.
        if (std.math.isFinite(self.extrinsic_scale) and self.extrinsic_scale > 1e-6) {
            dots.style = self.t0_info_style.over(self.style);
            for (1..sample_steps) |si| {
                const x0 = p_lo + (@as(f64, @floatFromInt(si - 1)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
                const x1 = p_lo + (@as(f64, @floatFromInt(si)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
                dots.line(x0, t0_vals[si - 1], x1, t0_vals[si]);
            }
        }

        // Expiry P&L segments colored green above breakeven and red below.
        const win_st = self.profit_success_style.over(self.style);
        const lose_st = self.loss_danger_style.over(self.style);
        for (1..sample_steps) |si| {
            const x0 = p_lo + (@as(f64, @floatFromInt(si - 1)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
            const x1 = p_lo + (@as(f64, @floatFromInt(si)) / @as(f64, @floatFromInt(sample_steps - 1))) * p_span;
            const mid_y = (exp_vals[si - 1] + exp_vals[si]) * 0.5;
            dots.style = if (mid_y >= 0) win_st else lose_st;
            dots.line(x0, exp_vals[si - 1], x1, exp_vals[si]);
        }

        if (self.focused) {
            const nx = std.math.clamp((sel_p - p_lo) / p_span, 0, 1);
            const ny = std.math.clamp((sel_pnl - y_lo) / (y_hi - y_lo), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "payoff diagram computes multi-leg expiry P&L and breakeven baseline" {
    var pd: PayoffDiagram = .{
        .title = "Wheat Straddle",
        .spot_price = 100,
        .legs = &.{
            .{ .kind = .call, .strike = 100, .premium = 4.5, .quantity = 1 },
            .{ .kind = .put, .strike = 100, .premium = 4.0, .quantity = 1 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, -8.5), pd.expiryPnl(100), 1e-6);
    try testing.expect(pd.expiryPnl(115) > 0);
    try testing.expect(pd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 17), pd.selected_step);
    try testing.expect(pd.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 8));
    defer buf.deinit();
    pd.render(.init(0, 0, 42, 8), &buf);
    try expectRender(testing.allocator, 0, 0, pd, "");
    try expectRender(testing.allocator, 1, 1, PayoffDiagram{}, "N");
}
