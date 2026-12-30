//! `TickerTape`: multi-symbol market quote table with price, direction arrow,
//! percent change, and inline mini sparkline bars.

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

pub const TickerQuote = struct {
    symbol: []const u8,
    price: f64,
    change_pct: f64 = 0,
    history: []const f64 = &.{},
};

const sparks = [_][]const u8{ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

pub const TickerTape = struct {
    quotes: []const TickerQuote = &.{},
    decimals: u8 = 2,
    show_sparkline: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No quotes",
    focused: bool = true,
    style: Style = .{},
    symbol_title_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green),
    down_danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Quote index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TickerTape) ?usize {
        return rows.take(&self.picked);
    }

    pub fn handleKey(self: *TickerTape, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.quotes.len, area.height);
    }

    pub fn handleMouse(self: *TickerTape, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.quotes.len);
    }

    fn cleanPrice(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e12) else 0;
    }

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -999.9, 999.9) else 0;
    }

    fn fmtPrice(v: f64, dec: u8, out: []u8) []const u8 {
        const p = cleanPrice(v);
        return switch (@min(dec, 4)) {
            0 => std.fmt.bufPrint(out, "{d:.0}", .{p}) catch "0",
            1 => std.fmt.bufPrint(out, "{d:.1}", .{p}) catch "0",
            2 => std.fmt.bufPrint(out, "{d:.2}", .{p}) catch "0",
            3 => std.fmt.bufPrint(out, "{d:.3}", .{p}) catch "0",
            else => std.fmt.bufPrint(out, "{d:.4}", .{p}) catch "0",
        };
    }

    pub fn render(self: TickerTape, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.quotes.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const sym_w = @max(@as(u16, 5), rows.widest(self.quotes, "symbol", @min(@as(u16, 12), area.width / 3)));
        var it = rows.visible(self, self.quotes.len, area);
        while (it.next()) |row| {
            const q = self.quotes[row.index];
            const current = row.index == @min(self.selected, self.quotes.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const pct = cleanPct(q.change_pct);
            const dir_glyph: []const u8, const dir_st = if (pct > 0.005)
                .{ "▲", self.up_success_style.over(base) }
            else if (pct < -0.005)
                .{ "▼", self.down_danger_style.over(base) }
            else
                .{ "─", meta };

            var rest = rows.column(row.rect, q.symbol, sym_w, self.symbol_title_style.over(base), buf);

            var p_buf: [32]u8 = undefined;
            const p_str = fmtPrice(q.price, self.decimals, &p_buf);
            rest = rows.number(rest, p_str, @min(@as(u16, 9), rest.width), base, buf);

            var c_buf: [24]u8 = undefined;
            const sign: []const u8 = if (pct > 0.005) "+" else "";
            const c_str = std.fmt.bufPrint(&c_buf, "{s} {s}{d:.2}%", .{ dir_glyph, sign, pct }) catch "─ 0.00%";
            rest = rows.column(rest, c_str, @min(@as(u16, 10), rest.width), dir_st, buf);

            if (self.show_sparkline and q.history.len > 0 and !rest.isEmpty()) {
                const count = @min(q.history.len, @as(usize, rest.width));
                const slice = q.history[q.history.len - count ..];
                var lo: f64 = std.math.inf(f64);
                var hi: f64 = -std.math.inf(f64);
                for (slice) |raw| {
                    const s = cleanPrice(raw);
                    lo = @min(lo, s);
                    hi = @max(hi, s);
                }
                const span = if (hi > lo and std.math.isFinite(hi - lo)) hi - lo else 1;
                for (slice, 0..) |raw, si| {
                    const norm = std.math.clamp((cleanPrice(raw) - lo) / span, 0, 1);
                    const bucket: usize = @intFromFloat(@round(norm * 7.0));
                    _ = buf.setCell(rest.x + @as(u16, @intCast(si)), rest.y, sparks[@min(bucket, 7)], dir_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ticker tape renders symbols, prices, signed percent changes and sparklines" {
    const tape: TickerTape = .{
        .focused = false,
        .quotes = &.{
            .{ .symbol = "WHEAT", .price = 14.50, .change_pct = 2.40, .history = &.{ 13.8, 14.0, 14.2, 14.5 } },
            .{ .symbol = "OLIVE", .price = 92.10, .change_pct = -1.15, .history = &.{ 94.0, 93.2, 92.5, 92.1 } },
        },
    };
    try expectRender(
        testing.allocator,
        33,
        2,
        tape,
        \\WHEAT     14.50 ▲ +2.40%   ▁▃▅█
        \\OLIVE     92.10 ▼ -1.15%   █▅▂▁
        ,
    );
    try expectRender(testing.allocator, 0, 0, tape, "");
    try expectRender(testing.allocator, 1, 1, TickerTape{}, "N");
}
