//! `TradeTape`: time-and-sales execution stream coloring aggressor side,
//! proportional print size bars, and `[BLK]` institutional block-trade flags.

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

pub const TradeSide = enum {
    buy,
    sell,
    cross,
};

pub const TapePrint = struct {
    timestamp: []const u8,
    symbol: []const u8 = "",
    price: f64,
    size: f64,
    side: TradeSide = .buy,
};

pub const TradeTape = struct {
    title: []const u8 = "Trade Tape",
    block_threshold: f64 = 500,
    prints: []const TapePrint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No prints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    buy_success_style: Style = Style.default.withFg(.green),
    sell_danger_style: Style = Style.default.withFg(.red),
    cross_muted_style: Style = Style.default.withDim(),
    block_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) @max(0.0, std.math.clamp(v, 0, 1e12)) else 0;
    }

    pub fn isBlock(self: TradeTape, p: TapePrint) bool {
        const thresh = @max(1.0, clean(self.block_threshold));
        return clean(p.size) >= thresh;
    }

    pub fn netDeltaVolume(self: TradeTape) f64 {
        var acc: f64 = 0;
        for (self.prints) |p| {
            const sz = clean(p.size);
            switch (p.side) {
                .buy => acc += sz,
                .sell => acc -= sz,
                .cross => {},
            }
        }
        return acc;
    }

    fn sideStyle(self: TradeTape, side: TradeSide) Style {
        return switch (side) {
            .buy => self.buy_success_style.over(self.style),
            .sell => self.sell_danger_style.over(self.style),
            .cross => self.cross_muted_style.over(self.style),
        };
    }

    fn sideTag(side: TradeSide) []const u8 {
        return switch (side) {
            .buy => "▲B",
            .sell => "▼S",
            .cross => "•X",
        };
    }

    pub fn handleKey(self: *TradeTape, key: Key) bool {
        const n = self.prints.len;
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

    pub fn handleMouse(self: *TradeTape, event: MouseEvent, area: Rect) bool {
        const n = self.prints.len;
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

    pub fn render(self: TradeTape, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.prints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        var max_sz: f64 = 1.0;
        var blocks: usize = 0;
        for (self.prints) |p| {
            max_sz = @max(max_sz, clean(p.size));
            if (self.isBlock(p)) blocks += 1;
        }
        const net = self.netDeltaVolume();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var dbuf: [20]u8 = undefined;
            const sign: []const u8 = if (net >= 0) "+" else "";
            const d_st = if (net >= 0)
                self.buy_success_style.over(self.style)
            else
                self.sell_danger_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "dVol {s}{s} blk:{d}",
                .{ sign, format.compact(net, &dbuf), blocks },
                d_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) curTop(sel, vis) else 0;
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.prints[idx];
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
            const blk = self.isBlock(p);
            const s_st = self.sideStyle(p.side);

            if (rem.width >= 14) {
                const flag: []const u8 = if (blk) "BLK" else " · ";
                const f_st = if (blk) self.block_accent_style.over(self.style) else meta;
                rem = rows.right(rem, flag, 8, f_st, buf);
            }

            if (rem.width >= 18) {
                const bw: u16 = @min(@as(u16, 7), rem.width / 4);
                if (bw >= 3) {
                    const bx = rem.x + rem.width - bw;
                    const fill_n: u16 = @intFromFloat(@round(std.math.clamp(clean(p.size) / max_sz, 0, 1) * @as(f64, @floatFromInt(bw))));
                    var c: u16 = 0;
                    while (c < bw) : (c += 1) {
                        _ = buf.setCell(
                            bx + c,
                            y,
                            if (c < fill_n) "█" else "░",
                            if (c < fill_n) (if (blk) self.block_accent_style.over(self.style) else s_st) else trk_st,
                        );
                    }
                    rem.width -= bw + 1;
                }
            }

            var pbuf: [16]u8 = undefined;
            var zbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s} @{s} x{s}",
                .{
                    sideTag(p.side),
                    format.compact(clean(p.price), &pbuf),
                    format.compact(clean(p.size), &zbuf),
                },
                s_st,
                buf,
            );

            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            if (p.symbol.len > 0) {
                var lbuf: [40]u8 = undefined;
                const txt = std.fmt.bufPrint(&lbuf, "{s} {s}", .{ p.timestamp, p.symbol }) catch p.timestamp;
                rows.cut(rem, txt, lbl_st, buf);
            } else {
                rows.cut(rem, p.timestamp, lbl_st, buf);
            }
        }
    }

    fn curTop(sel: usize, vis: usize) usize {
        return sel - vis + 1;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "trade tape renders prints aggressor delta and block trade flags" {
    var tt: TradeTape = .{
        .title = "Cocoa Prints",
        .block_threshold = 400,
        .prints = &.{
            .{ .timestamp = "09:31:02", .symbol = "CCK", .price = 102.4, .size = 120, .side = .buy },
            .{ .timestamp = "09:31:05", .symbol = "CCK", .price = 102.6, .size = 650, .side = .buy },
            .{ .timestamp = "09:31:09", .symbol = "CCK", .price = 102.3, .size = 210, .side = .sell },
        },
    };
    try testing.expect(!tt.isBlock(tt.prints[0]));
    try testing.expect(tt.isBlock(tt.prints[1]));
    try testing.expectApproxEqAbs(@as(f64, 560.0), tt.netDeltaVolume(), 0.01);
    try testing.expect(tt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tt.selected);
    try testing.expect(tt.handleMouse(.{ .col = 5, .row = 2, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    tt.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, tt, "");
    try expectRender(testing.allocator, 1, 1, TradeTape{}, "N");
}
