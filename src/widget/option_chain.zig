//! `OptionChain`: strike-centered straddle table pairing call and put bid/ask
//! quotes, implied volatility, volume, and open interest around spot.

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

pub const OptionStrikeRow = struct {
    strike: f64,
    call_bid: f64,
    call_ask: f64,
    call_iv: f64 = 0,
    call_vol: u32 = 0,
    call_oi: u32 = 0,
    put_bid: f64,
    put_ask: f64,
    put_iv: f64 = 0,
    put_vol: u32 = 0,
    put_oi: u32 = 0,
};

pub const OptionChain = struct {
    title: []const u8 = "Option Chain",
    expiry: []const u8 = "30D",
    spot_price: f64 = 100.0,
    strikes: []const OptionStrikeRow = &.{},
    selected_row: usize = 0,
    selected_put: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No strikes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    itm_success_style: Style = Style.default.withFg(.green),
    otm_muted_style: Style = Style.default.withDim(),
    atm_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    strike_info_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn atmIndex(self: OptionChain) usize {
        if (self.strikes.len == 0) return 0;
        const spot = clean(self.spot_price);
        var best: usize = 0;
        var best_d: f64 = @abs(clean(self.strikes[0].strike) - spot);
        for (self.strikes, 0..) |row, idx| {
            const d = @abs(clean(row.strike) - spot);
            if (d < best_d) {
                best_d = d;
                best = idx;
            }
        }
        return best;
    }

    pub fn handleKey(self: *OptionChain, key: Key) bool {
        const n = self.strikes.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected_row, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            if (!self.selected_put) return false;
            self.selected_put = false;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            if (self.selected_put) return false;
            self.selected_put = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *OptionChain, event: MouseEvent, area: Rect) bool {
        const n = self.strikes.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const has_col_hdr = area.height >= 4;
            const skip: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_col_hdr));
            const body = rows.below(area, skip);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected_row = @min(top + (event.row - body.y), n - 1);
            self.selected_put = (event.col >= body.x + body.width / 2);
            return true;
        }
        return false;
    }

    pub fn render(self: OptionChain, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.strikes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected_row, n - 1);
        const sr = self.strikes[sel];
        const spot = clean(self.spot_price);
        const atm = self.atmIndex();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var kbuf: [20]u8 = undefined;
            var ivbuf: [20]u8 = undefined;
            var oibuf: [20]u8 = undefined;
            const side: []const u8 = if (self.selected_put) "P" else "C";
            const iv = if (self.selected_put) clean(sr.put_iv) else clean(sr.call_iv);
            const oi: f64 = @floatFromInt(if (self.selected_put) sr.put_oi else sr.call_oi);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}{s} IV:{s}% OI:{s}",
                .{
                    format.compact(clean(sr.strike), &kbuf),
                    side,
                    format.compact(iv, &ivbuf),
                    format.compact(oi, &oibuf),
                },
                meta,
                buf,
            );
            var tbuf: [48]u8 = undefined;
            var sbuf: [20]u8 = undefined;
            const full_t = std.fmt.bufPrint(
                &tbuf,
                "{s} {s} @{s}",
                .{ self.title, self.expiry, format.compact(spot, &sbuf) },
            ) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const strike_w: u16 = @min(body.width, @min(@as(u16, 9), @max(@as(u16, 5), body.width / 5)));
        const side_w: u16 = (body.width -| strike_w) / 2;
        const strike_x: u16 = body.x + side_w;
        const put_x: u16 = strike_x + strike_w;

        if (area.height >= 4 and body.height >= 2 and side_w >= 6) {
            rows.cut(.init(body.x, body.y, side_w, 1), "CALL Bid/Ask IV", meta, buf);
            rows.cut(.init(strike_x, body.y, strike_w, 1), "│STRIKE │", meta, buf);
            rows.cut(.init(put_x, body.y, body.right() -| put_x, 1), "Bid/Ask IV PUT", meta, buf);
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const row = self.strikes[idx];
            const k = clean(row.strike);
            const y = body.y + r;

            const call_itm = k <= spot;
            const put_itm = k >= spot;
            const is_atm = idx == atm;
            const call_sel = (idx == sel) and !self.selected_put and self.focused;
            const put_sel = (idx == sel) and self.selected_put and self.focused;

            // Left Call leg.
            if (side_w > 0) {
                const c_st = if (call_sel)
                    self.selected_style.over(self.style)
                else if (call_itm)
                    self.itm_success_style.over(self.style)
                else
                    self.otm_muted_style.over(self.style);
                var b1: [16]u8 = undefined;
                var b2: [16]u8 = undefined;
                var b3: [16]u8 = undefined;
                var cbuf: [40]u8 = undefined;
                const mark: []const u8 = if (call_sel) "◆" else if (call_itm) "+" else " ";
                const c_txt = std.fmt.bufPrint(
                    &cbuf,
                    "{s}{s}/{s} {s}%",
                    .{
                        mark,
                        format.compact(clean(row.call_bid), &b1),
                        format.compact(clean(row.call_ask), &b2),
                        format.compact(clean(row.call_iv), &b3),
                    },
                ) catch "";
                rows.cut(.init(body.x, y, side_w, 1), c_txt, c_st, buf);
            }

            // Center Strike column.
            if (strike_w > 0) {
                const k_st = if (is_atm)
                    self.atm_accent_style.over(self.style)
                else
                    self.strike_info_style.over(self.style);
                var kb: [16]u8 = undefined;
                var sline: [24]u8 = undefined;
                const star: []const u8 = if (is_atm) "*" else " ";
                const k_txt = std.fmt.bufPrint(
                    &sline,
                    "│{s}{s}│",
                    .{ format.compact(k, &kb), star },
                ) catch "│";
                rows.cut(.init(strike_x, y, strike_w, 1), k_txt, k_st, buf);
            }

            // Right Put leg.
            const put_w = body.right() -| put_x;
            if (put_w > 0) {
                const p_st = if (put_sel)
                    self.selected_style.over(self.style)
                else if (put_itm)
                    self.itm_success_style.over(self.style)
                else
                    self.otm_muted_style.over(self.style);
                var b1: [16]u8 = undefined;
                var b2: [16]u8 = undefined;
                var b3: [16]u8 = undefined;
                var pbuf: [40]u8 = undefined;
                const mark: []const u8 = if (put_sel) "◆" else if (put_itm) "+" else " ";
                const p_txt = std.fmt.bufPrint(
                    &pbuf,
                    "{s}{s}/{s} {s}%",
                    .{
                        mark,
                        format.compact(clean(row.put_bid), &b1),
                        format.compact(clean(row.put_ask), &b2),
                        format.compact(clean(row.put_iv), &b3),
                    },
                ) catch "";
                rows.cut(.init(put_x, y, put_w, 1), p_txt, p_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "option chain renders straddle strikes and switches call and put focus" {
    var oc: OptionChain = .{
        .title = "Wheat Options",
        .spot_price = 100.0,
        .strikes = &.{
            .{ .strike = 95, .call_bid = 6.8, .call_ask = 7.1, .call_iv = 24, .call_oi = 920, .put_bid = 1.6, .put_ask = 1.8, .put_iv = 25, .put_oi = 1100 },
            .{ .strike = 100, .call_bid = 3.4, .call_ask = 3.6, .call_iv = 22, .call_oi = 1850, .put_bid = 3.3, .put_ask = 3.5, .put_iv = 22, .put_oi = 1740 },
            .{ .strike = 105, .call_bid = 1.4, .call_ask = 1.6, .call_iv = 23, .call_oi = 1320, .put_bid = 6.3, .put_ask = 6.6, .put_iv = 24, .put_oi = 860 },
        },
    };
    try testing.expectEqual(@as(usize, 1), oc.atmIndex());
    try testing.expect(oc.handleKey(.{ .code = .down }));
    try testing.expect(oc.handleKey(.{ .code = .right }));
    try testing.expect(oc.selected_put);
    try testing.expect(oc.handleMouse(.{ .col = 4, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    try testing.expect(!oc.selected_put);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    oc.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, oc, "");
    try expectRender(testing.allocator, 1, 1, OptionChain{}, "N");
}
