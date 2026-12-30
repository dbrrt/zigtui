//! `OrderBook`: bid and ask price ladder with spread summary and cumulative or
//! per-level depth bars.

const bars = @import("../bars.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BookLevel = struct {
    price: f64,
    size: f64,
};

pub const OrderBook = struct {
    symbol: []const u8 = "",
    /// Ask levels ordered from best (lowest) ask upward.
    asks: []const BookLevel = &.{},
    /// Bid levels ordered from best (highest) bid downward.
    bids: []const BookLevel = &.{},
    decimals: u8 = 2,
    show_spread: bool = true,
    show_cumulative: bool = true,
    empty_text: []const u8 = "Empty order book",
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ask_danger_style: Style = Style.default.withFg(.red),
    bid_success_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e15) else 0;
    }

    fn fmtPrice(v: f64, dec: u8, out: []u8) []const u8 {
        const p = clean(v);
        return switch (@min(dec, 4)) {
            0 => std.fmt.bufPrint(out, "{d:.0}", .{p}) catch "0",
            1 => std.fmt.bufPrint(out, "{d:.1}", .{p}) catch "0",
            2 => std.fmt.bufPrint(out, "{d:.2}", .{p}) catch "0",
            3 => std.fmt.bufPrint(out, "{d:.3}", .{p}) catch "0",
            else => std.fmt.bufPrint(out, "{d:.4}", .{p}) catch "0",
        };
    }

    pub fn render(self: OrderBook, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.asks.len == 0 and self.bids.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const has_spread = self.show_spread and area.height >= 3;
        const ladder_rows = area.height -| @intFromBool(has_spread);
        const ask_slots: usize = if (self.bids.len == 0)
            @min(self.asks.len, ladder_rows)
        else if (self.asks.len == 0)
            0
        else
            @min(self.asks.len, ladder_rows / 2);
        const bid_slots: usize = @min(self.bids.len, ladder_rows -| ask_slots);

        var max_depth: f64 = 1;
        {
            var cum: f64 = 0;
            for (self.asks[0..ask_slots]) |lvl| {
                const sz = clean(lvl.size);
                cum += sz;
                max_depth = @max(max_depth, if (self.show_cumulative) cum else sz);
            }
            cum = 0;
            for (self.bids[0..bid_slots]) |lvl| {
                const sz = clean(lvl.size);
                cum += sz;
                max_depth = @max(max_depth, if (self.show_cumulative) cum else sz);
            }
        }

        var y_idx: usize = 0;
        // Draw asks from highest displayed down to best ask (`asks[0]`).
        var a_rev = ask_slots;
        while (a_rev > 0) {
            a_rev -= 1;
            var cum: f64 = 0;
            for (self.asks[0 .. a_rev + 1]) |l| cum += clean(l.size);
            self.drawLevel(
                rows.rowRect(area, y_idx),
                "▾",
                self.asks[a_rev],
                cum,
                max_depth,
                self.ask_danger_style.over(self.style),
                buf,
            );
            y_idx += 1;
        }

        if (has_spread) {
            const row = rows.rowRect(area, y_idx);
            const best_ask = if (self.asks.len > 0) clean(self.asks[0].price) else 0;
            const best_bid = if (self.bids.len > 0) clean(self.bids[0].price) else 0;
            const spread = if (best_ask >= best_bid and best_bid > 0) best_ask - best_bid else 0;
            var sp_buf: [32]u8 = undefined;
            const sp_str = fmtPrice(spread, self.decimals, &sp_buf);

            var r = row;
            r = rows.rightFmt(r, 8, "spread {s}", .{sp_str}, meta, buf);
            const title = if (self.symbol.len > 0) self.symbol else "book";
            rows.cut(r, title, self.header_style.over(self.style), buf);
            y_idx += 1;
        }

        for (self.bids[0..bid_slots], 0..) |lvl, bi| {
            var cum: f64 = 0;
            for (self.bids[0 .. bi + 1]) |l| cum += clean(l.size);
            self.drawLevel(
                rows.rowRect(area, y_idx),
                "▴",
                lvl,
                cum,
                max_depth,
                self.bid_success_style.over(self.style),
                buf,
            );
            y_idx += 1;
        }
    }

    fn drawLevel(
        self: OrderBook,
        row: Rect,
        icon: []const u8,
        lvl: BookLevel,
        cum: f64,
        max_depth: f64,
        side_st: Style,
        buf: *Buffer,
    ) void {
        if (row.isEmpty()) return;
        const meta = self.meta_style.over(self.style);
        const track = self.unfilled_style.over(self.style);

        var p_buf: [32]u8 = undefined;
        var s_buf: [32]u8 = undefined;
        const p_str = fmtPrice(lvl.price, self.decimals, &p_buf);
        const s_str = format.compact(clean(lvl.size), &s_buf);

        var rest = rows.left(row, icon, side_st, buf);
        rest = rows.skip(rest, 1);
        rest = rows.number(rest, p_str, @min(@as(u16, 9), rest.width), side_st, buf);
        rest = rows.number(rest, s_str, @min(@as(u16, 6), rest.width), self.style, buf);
        if (self.show_cumulative and rest.width >= 12) {
            var c_buf: [32]u8 = undefined;
            rest = rows.number(rest, format.compact(cum, &c_buf), 6, meta, buf);
        }
        if (rest.isEmpty()) return;

        buf.fill(rest, "·", track);
        const metric = if (self.show_cumulative) cum else clean(lvl.size);
        const eighths: u32 = @as(u32, rest.width) * 8;
        const fill: u32 = @intFromFloat(@round(std.math.clamp(metric / @max(max_depth, 1e-9), 0, 1) * @as(f64, @floatFromInt(eighths))));
        if (fill > 0) bars.draw(buf, rest, .right, 0, fill, side_st);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "order book renders ask and bid ladder with spread and cumulative depth" {
    const book: OrderBook = .{
        .symbol = "WHEAT/USD",
        .asks = &.{
            .{ .price = 14.50, .size = 100 },
            .{ .price = 14.55, .size = 100 },
        },
        .bids = &.{
            .{ .price = 14.40, .size = 80 },
            .{ .price = 14.35, .size = 120 },
        },
    };
    try expectRender(
        testing.allocator,
        36,
        5,
        book,
        \\▾     14.55    100    200 ██████████
        \\▾     14.50    100    100 █████·····
        \\WHEAT/USD                spread 0.10
        \\▴     14.40     80     80 ████······
        \\▴     14.35    120    200 ██████████
        ,
    );
    try expectRender(testing.allocator, 0, 0, book, "");
    try expectRender(testing.allocator, 1, 1, OrderBook{}, "E");
}
