//! `DepthChart`: mirrored cumulative order-book bid and ask liquidity walls
//! converging on the mid-market spread price.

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

pub const DepthLevel = struct {
    price: f64,
    size: f64,
};

pub const DepthChart = struct {
    title: []const u8 = "Market Depth",
    /// Bid levels ordered best-bid-first (descending price) or any order.
    bids: []const DepthLevel = &.{},
    /// Ask levels ordered best-ask-first (ascending price) or any order.
    asks: []const DepthLevel = &.{},
    /// Selected column index across `[0, bids.len + asks.len)`.
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No book depth",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bid_success_style: Style = Style.default.withFg(.green),
    ask_danger_style: Style = Style.default.withFg(.red),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const blocks = [_][]const u8{ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };
    const max_side: usize = 64;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e12) else 0;
    }

    fn lessPrice(_: void, a: DepthLevel, b: DepthLevel) bool {
        return clean(a.price) < clean(b.price);
    }

    pub fn midPrice(self: DepthChart) f64 {
        var best_bid: f64 = 0;
        for (self.bids) |b| best_bid = @max(best_bid, clean(b.price));
        var best_ask: f64 = std.math.inf(f64);
        for (self.asks) |a| best_ask = @min(best_ask, clean(a.price));
        if (self.bids.len > 0 and self.asks.len > 0 and std.math.isFinite(best_ask)) {
            return (best_bid + best_ask) * 0.5;
        }
        if (self.bids.len > 0) return best_bid;
        return if (std.math.isFinite(best_ask)) best_ask else 0;
    }

    pub fn handleKey(self: *DepthChart, key: Key) bool {
        const n = @min(self.bids.len, max_side) + @min(self.asks.len, max_side);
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

    pub fn handleMouse(self: *DepthChart, event: MouseEvent, area: Rect) bool {
        const n = @min(self.bids.len, max_side) + @min(self.asks.len, max_side);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const rel: usize = event.col - area.x;
        self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
        return true;
    }

    pub fn render(self: DepthChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const nb = @min(self.bids.len, max_side);
        const na = @min(self.asks.len, max_side);
        if (nb + na == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        // Sort bids ascending by price (left-to-mid), asks ascending (mid-to-right).
        var b_sorted: [max_side]DepthLevel = undefined;
        var a_sorted: [max_side]DepthLevel = undefined;
        for (0..nb) |i| b_sorted[i] = self.bids[i];
        for (0..na) |i| a_sorted[i] = self.asks[i];
        std.mem.sort(DepthLevel, b_sorted[0..nb], {}, lessPrice);
        std.mem.sort(DepthLevel, a_sorted[0..na], {}, lessPrice);

        // Cumulative depth outwards from the mid spread.
        var b_cum: [max_side]f64 = undefined;
        var a_cum: [max_side]f64 = undefined;
        var acc: f64 = 0;
        var bi_rev: usize = nb;
        while (bi_rev > 0) {
            bi_rev -= 1;
            acc += clean(b_sorted[bi_rev].size);
            b_cum[bi_rev] = acc;
        }
        var max_cum = @max(1e-6, acc);
        acc = 0;
        for (0..na) |ai| {
            acc += clean(a_sorted[ai].size);
            a_cum[ai] = acc;
        }
        max_cum = @max(max_cum, acc);

        const total_lvls = nb + na;
        const sel = @min(self.selected, total_lvls - 1);
        const sel_is_bid = sel < nb;
        const sel_price = if (sel_is_bid) clean(b_sorted[sel].price) else clean(a_sorted[sel - nb].price);
        const sel_depth = if (sel_is_bid) b_cum[sel] else a_cum[sel - nb];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var mbuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var dbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "mid={s} {s}@{s}={s}",
                .{
                    format.compact(self.midPrice(), &mbuf),
                    if (sel_is_bid) "bid" else "ask",
                    format.compact(sel_price, &pbuf),
                    format.compact(sel_depth, &dbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const mid_col: u16 = if (nb == 0)
            0
        else if (na == 0)
            plot.width
        else
            plot.width / 2;

        const bid_st = self.bid_success_style.over(self.style);
        const ask_st = self.ask_danger_style.over(self.style);
        const sub_total: f64 = @floatFromInt(@as(u32, plot.height) * 8);

        // Draw left bid wall.
        if (nb > 0 and mid_col > 0) {
            var cx: u16 = 0;
            while (cx < mid_col) : (cx += 1) {
                const idx = @min((@as(usize, cx) * nb) / @as(usize, mid_col), nb - 1);
                const units = std.math.clamp(b_cum[idx] / max_cum, 0, 1) * sub_total;
                const full_rows: u16 = @intFromFloat(@floor(units / 8.0));
                const rem_eighths: usize = @intFromFloat(@floor(@mod(units, 8.0)));
                var ry: u16 = 0;
                while (ry < full_rows and ry < plot.height) : (ry += 1) {
                    _ = buf.setCell(plot.x + cx, plot.y + plot.height - 1 - ry, "█", bid_st);
                }
                if (full_rows < plot.height and rem_eighths > 0) {
                    _ = buf.setCell(plot.x + cx, plot.y + plot.height - 1 - full_rows, blocks[rem_eighths - 1], bid_st);
                }
            }
        }

        // Mid-market spread divider.
        if (nb > 0 and na > 0 and mid_col < plot.width) {
            var ry: u16 = 0;
            while (ry < plot.height) : (ry += 1) {
                _ = buf.setCell(plot.x + mid_col, plot.y + ry, "│", self.axis_style.over(self.style));
            }
        }

        // Draw right ask wall.
        const ask_start: u16 = if (nb > 0 and na > 0 and mid_col + 1 < plot.width) mid_col + 1 else mid_col;
        if (na > 0 and ask_start < plot.width) {
            const ask_w = plot.width - ask_start;
            var dx: u16 = 0;
            while (dx < ask_w) : (dx += 1) {
                const idx = @min((@as(usize, dx) * na) / @as(usize, ask_w), na - 1);
                const units = std.math.clamp(a_cum[idx] / max_cum, 0, 1) * sub_total;
                const full_rows: u16 = @intFromFloat(@floor(units / 8.0));
                const rem_eighths: usize = @intFromFloat(@floor(@mod(units, 8.0)));
                var ry: u16 = 0;
                while (ry < full_rows and ry < plot.height) : (ry += 1) {
                    _ = buf.setCell(plot.x + ask_start + dx, plot.y + plot.height - 1 - ry, "█", ask_st);
                }
                if (full_rows < plot.height and rem_eighths > 0) {
                    _ = buf.setCell(plot.x + ask_start + dx, plot.y + plot.height - 1 - full_rows, blocks[rem_eighths - 1], ask_st);
                }
            }
        }

        if (self.focused) {
            const cur_x: u16 = if (sel_is_bid and mid_col > 0)
                @intCast((sel * @as(usize, mid_col - 1)) / @max(@as(usize, 1), nb - 1))
            else if (!sel_is_bid and ask_start < plot.width)
                ask_start + @as(u16, @intCast(((sel - nb) * @as(usize, plot.width - ask_start - 1)) / @max(@as(usize, 1), na - 1)))
            else
                0;
            const ny = std.math.clamp(sel_depth / max_cum, 0, 1);
            const cur_y: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + @min(cur_x, plot.width - 1), plot.y + cur_y, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "depth chart renders mirrored cumulative bid and ask walls" {
    var dc: DepthChart = .{
        .title = "Tuna Auction Depth",
        .bids = &.{
            .{ .price = 99.5, .size = 12 },
            .{ .price = 99.0, .size = 24 },
            .{ .price = 98.5, .size = 38 },
        },
        .asks = &.{
            .{ .price = 100.5, .size = 14 },
            .{ .price = 101.0, .size = 26 },
            .{ .price = 101.5, .size = 42 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 100.0), dc.midPrice(), 1e-6);
    try testing.expect(dc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), dc.selected);
    try testing.expect(dc.handleMouse(.{ .col = 28, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 7));
    defer buf.deinit();
    dc.render(.init(0, 0, 42, 7), &buf);
    try expectRender(testing.allocator, 0, 0, dc, "");
    try expectRender(testing.allocator, 1, 1, DepthChart{}, "N");
}
