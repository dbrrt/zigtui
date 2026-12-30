//! `HeikinAshiChart`: smoothed averaged-bar candlesticks (`HA-Open`, `HA-High`,
//! `HA-Low`, `HA-Close`) highlighting sustained momentum and reversal wicks.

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

pub const HaCandle = struct {
    open: f64,
    high: f64,
    low: f64,
    close: f64,
};

pub const HeikinAshiChart = struct {
    title: []const u8 = "Heikin-Ashi",
    candles: []const HaCandle = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No candles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bull_success_style: Style = Style.default.withFg(.green).withBold(),
    bear_danger_style: Style = Style.default.withFg(.red).withBold(),
    wick_muted_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_bars: usize = 96;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn transform(self: HeikinAshiChart, out: *[max_bars]HaCandle) usize {
        const n = @min(self.candles.len, max_bars);
        if (n == 0) return 0;
        for (self.candles[0..n], 0..) |raw, i| {
            const o = clean(raw.open);
            const c = clean(raw.close);
            const h = @max(@max(o, c), clean(raw.high));
            const l = @min(@min(o, c), clean(raw.low));
            const ha_close = (o + h + l + c) * 0.25;
            const ha_open = if (i == 0) (o + c) * 0.5 else (out[i - 1].open + out[i - 1].close) * 0.5;
            const ha_high = @max(h, @max(ha_open, ha_close));
            const ha_low = @min(l, @min(ha_open, ha_close));
            out[i] = .{
                .open = ha_open,
                .high = ha_high,
                .low = ha_low,
                .close = ha_close,
            };
        }
        return n;
    }

    pub fn handleKey(self: *HeikinAshiChart, key: Key) bool {
        const n = @min(self.candles.len, max_bars);
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HeikinAshiChart, event: MouseEvent, area: Rect) bool {
        const n = @min(self.candles.len, max_bars);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const rel: usize = event.col - area.x;
        self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
        return true;
    }

    pub fn render(self: HeikinAshiChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var ha: [max_bars]HaCandle = undefined;
        const n = self.transform(&ha);
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var p_lo = ha[0].low;
        var p_hi = ha[0].high;
        for (ha[0..n]) |bar| {
            p_lo = @min(p_lo, bar.low);
            p_hi = @max(p_hi, bar.high);
        }
        const span = @max(1e-6, p_hi - p_lo);

        const sel = @min(self.selected, n - 1);
        const sb = ha[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var obuf: [20]u8 = undefined;
            var cbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "#{d} HA {s}->{s}",
                .{
                    sel + 1,
                    format.compact(sb.open, &obuf),
                    format.compact(sb.close, &cbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const vis: usize = @min(n, @as(usize, plot.width));
        const start_idx: usize = if (sel >= vis) sel - vis + 1 else 0;
        const slot_w: usize = @max(@as(usize, 1), @as(usize, plot.width) / vis);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        const bull_st = self.bull_success_style.over(self.style);
        const bear_st = self.bear_danger_style.over(self.style);
        const wick_st = self.wick_muted_style.over(self.style);

        for (0..vis) |vi| {
            const bi = start_idx + vi;
            const bar = ha[bi];
            const x0_usz = vi * slot_w;
            if (x0_usz >= plot.width) break;
            const cx = plot.x + @as(u16, @intCast(x0_usz + @min(slot_w / 2, plot.width - 1 - x0_usz)));

            const bull = bar.close >= bar.open;
            const body_hi = @max(bar.open, bar.close);
            const body_lo = @min(bar.open, bar.close);

            const y_wick_top: u16 = @intFromFloat(@round((1.0 - std.math.clamp((bar.high - p_lo) / span, 0, 1)) * h_max));
            const y_wick_bot: u16 = @intFromFloat(@round((1.0 - std.math.clamp((bar.low - p_lo) / span, 0, 1)) * h_max));
            const y_body_top: u16 = @intFromFloat(@round((1.0 - std.math.clamp((body_hi - p_lo) / span, 0, 1)) * h_max));
            const y_body_bot: u16 = @intFromFloat(@round((1.0 - std.math.clamp((body_lo - p_lo) / span, 0, 1)) * h_max));

            var ry: u16 = y_wick_top;
            while (ry <= y_wick_bot and ry < plot.height) : (ry += 1) {
                _ = buf.setCell(cx, plot.y + ry, "│", wick_st);
            }

            const bst = if (bull) bull_st else bear_st;
            const bglyph = if (bull) "█" else "▓";
            ry = y_body_top;
            while (ry <= y_body_bot and ry < plot.height) : (ry += 1) {
                _ = buf.setCell(cx, plot.y + ry, bglyph, bst);
            }

            if (bi == sel and self.focused) {
                const close_y: u16 = @intFromFloat(@round((1.0 - std.math.clamp((bar.close - p_lo) / span, 0, 1)) * h_max));
                _ = buf.setCell(cx, plot.y + close_y, "◆", self.selected_style.over(self.style));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "heikin-ashi chart smooths OHLC bars and renders momentum bodies" {
    var hac: HeikinAshiChart = .{
        .title = "Wheat Futures HA",
        .candles = &.{
            .{ .open = 520, .high = 528, .low = 518, .close = 526 },
            .{ .open = 526, .high = 534, .low = 524, .close = 532 },
            .{ .open = 532, .high = 538, .low = 529, .close = 535 },
            .{ .open = 535, .high = 536, .low = 522, .close = 524 },
        },
    };
    var ha: [HeikinAshiChart.max_bars]HaCandle = undefined;
    try testing.expectEqual(@as(usize, 4), hac.transform(&ha));
    try testing.expectApproxEqAbs(@as(f64, 523.0), ha[0].close, 1e-6);
    try testing.expect(hac.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), hac.selected);
    try testing.expect(hac.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    hac.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, hac, "");
    try expectRender(testing.allocator, 1, 1, HeikinAshiChart{}, "N");
}
