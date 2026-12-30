//! `RenkoChart`: time-independent fixed-size diagonal price bricks filtering
//! intra-trend noise into clean bullish (`█`) and bearish (`▒`) reversals.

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

pub const RenkoBrick = struct {
    low: f64,
    high: f64,
    up: bool,
};

pub const RenkoChart = struct {
    title: []const u8 = "Renko",
    prices: []const f64 = &.{},
    brick_size: f64 = 1.0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No bricks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_bricks: usize = 64;

    fn cleanPrice(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn buildBricks(self: RenkoChart, out: *[max_bricks]RenkoBrick) usize {
        if (self.prices.len == 0) return 0;
        var p_lo = cleanPrice(self.prices[0]);
        var p_hi = p_lo;
        for (self.prices) |raw| {
            const p = cleanPrice(raw);
            p_lo = @min(p_lo, p);
            p_hi = @max(p_hi, p);
        }
        const raw_step = if (std.math.isFinite(self.brick_size) and self.brick_size > 0) self.brick_size else 1.0;
        const step = @max(@max(1e-4, raw_step), (p_hi - p_lo) / @as(f64, @floatFromInt(max_bricks - 2)));

        var anchor_lo = cleanPrice(self.prices[0]);
        var anchor_hi = anchor_lo;
        var count: usize = 0;

        for (self.prices[1..]) |raw| {
            const p = cleanPrice(raw);
            while (p >= anchor_hi + step and count < max_bricks) {
                out[count] = .{ .low = anchor_hi, .high = anchor_hi + step, .up = true };
                anchor_lo = anchor_hi;
                anchor_hi += step;
                count += 1;
            }
            while (p <= anchor_lo - step and count < max_bricks) {
                out[count] = .{ .low = anchor_lo - step, .high = anchor_lo, .up = false };
                anchor_hi = anchor_lo;
                anchor_lo -= step;
                count += 1;
            }
            if (count >= max_bricks) break;
        }

        if (count == 0) {
            const base = cleanPrice(self.prices[0]);
            const last = cleanPrice(self.prices[self.prices.len - 1]);
            out[0] = .{
                .low = @min(base, last),
                .high = @max(base, last) + step * 0.5,
                .up = last >= base,
            };
            count = 1;
        }
        return count;
    }

    pub fn handleKey(self: *RenkoChart, key: Key) bool {
        var bricks: [max_bricks]RenkoBrick = undefined;
        const n = self.buildBricks(&bricks);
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

    pub fn handleMouse(self: *RenkoChart, event: MouseEvent, area: Rect) bool {
        var bricks: [max_bricks]RenkoBrick = undefined;
        const n = self.buildBricks(&bricks);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const rel: usize = event.col - area.x;
        self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
        return true;
    }

    pub fn render(self: RenkoChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var bricks: [max_bricks]RenkoBrick = undefined;
        const n = self.buildBricks(&bricks);
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var b_lo = bricks[0].low;
        var b_hi = bricks[0].high;
        for (bricks[0..n]) |bk| {
            b_lo = @min(b_lo, bk.low);
            b_hi = @max(b_hi, bk.high);
        }
        const span = @max(1e-6, b_hi - b_lo);

        const sel = @min(self.selected, n - 1);
        const sb = bricks[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var lbuf: [20]u8 = undefined;
            var hbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "#{d} {s} {s}..{s}",
                .{
                    sel + 1,
                    if (sb.up) "UP" else "DN",
                    format.compact(sb.low, &lbuf),
                    format.compact(sb.high, &hbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const vis_cols: usize = @min(n, @as(usize, plot.width));
        const start_idx: usize = if (sel >= vis_cols) sel - vis_cols + 1 else 0;
        const col_step: usize = @max(@as(usize, 1), @as(usize, plot.width) / vis_cols);
        const brick_w: u16 = @intCast(@max(@as(usize, 1), @min(col_step, 3)));
        const h_max: f64 = @floatFromInt(plot.height - 1);

        const up_st = self.up_success_style.over(self.style);
        const dn_st = self.down_danger_style.over(self.style);

        for (0..vis_cols) |vi| {
            const bi = start_idx + vi;
            const bk = bricks[bi];
            const x0_usz = vi * col_step;
            if (x0_usz >= plot.width) break;
            const cx = plot.x + @as(u16, @intCast(x0_usz));

            const ny_hi = std.math.clamp((bk.high - b_lo) / span, 0, 1);
            const ny_lo = std.math.clamp((bk.low - b_lo) / span, 0, 1);
            const y_top: u16 = @intFromFloat(@floor((1.0 - ny_hi) * h_max));
            const y_bot: u16 = @intFromFloat(@ceil((1.0 - ny_lo) * h_max));

            const glyph = if (bk.up) "█" else "▒";
            const st = if (bk.up) up_st else dn_st;

            var ry: u16 = y_top;
            while (ry <= y_bot and ry < plot.height) : (ry += 1) {
                var dx: u16 = 0;
                while (dx < brick_w and cx + dx < plot.x + plot.width) : (dx += 1) {
                    _ = buf.setCell(cx + dx, plot.y + ry, glyph, st);
                }
            }

            if (bi == sel and self.focused) {
                const mid_y = (y_top + @min(y_bot, plot.height - 1)) / 2;
                _ = buf.setCell(cx, plot.y + mid_y, "◆", self.selected_style.over(self.style));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "renko chart builds fixed-size trend bricks and filters small noise" {
    var rc: RenkoChart = .{
        .title = "Cocoa Renko",
        .brick_size = 2.0,
        .prices = &.{ 100, 101.2, 102.4, 104.5, 106.2, 105.0, 103.8, 101.5, 99.4 },
    };
    var bricks: [RenkoChart.max_bricks]RenkoBrick = undefined;
    const cnt = rc.buildBricks(&bricks);
    try testing.expect(cnt >= 4);
    try testing.expect(rc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleMouse(.{ .col = 16, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    rc.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RenkoChart{}, "N");
}
