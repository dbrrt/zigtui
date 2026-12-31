//! `PositionTable`: open holdings grid showing long/short quantity, average
//! cost vs mark price, unrealized P&L, and intraday percentage change.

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

pub const PositionRow = struct {
    symbol: []const u8,
    quantity: f64,
    avg_cost: f64,
    mark_price: f64,
    day_change_pct: f64 = 0,
};

pub const PositionTable = struct {
    title: []const u8 = "Open Positions",
    currency: []const u8 = "$",
    positions: []const PositionRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No open positions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    profit_success_style: Style = Style.default.withFg(.green).withBold(),
    loss_danger_style: Style = Style.default.withFg(.red).withBold(),
    long_info_style: Style = Style.default.withFg(.cyan),
    short_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn unrealizedPnl(p: PositionRow) f64 {
        return clean(p.quantity) * (clean(p.mark_price) - clean(p.avg_cost));
    }

    pub fn totalUnrealizedPnl(self: PositionTable) f64 {
        var acc: f64 = 0;
        for (self.positions) |p| acc += unrealizedPnl(p);
        return acc;
    }

    pub fn handleKey(self: *PositionTable, key: Key) bool {
        const n = self.positions.len;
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

    pub fn handleMouse(self: *PositionTable, event: MouseEvent, area: Rect) bool {
        const n = self.positions.len;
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
            const has_cols = area.height >= 4;
            const skip: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_cols));
            const body = rows.below(area, skip);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: PositionTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.positions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const net = self.totalUnrealizedPnl();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var nbuf: [20]u8 = undefined;
            const net_st = if (net >= 0)
                self.profit_success_style.over(self.style)
            else
                self.loss_danger_style.over(self.style);
            const sign: []const u8 = if (net >= 0) "+" else "-";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "uP&L {s}{s}{s} ({d})",
                .{ sign, self.currency, format.compact(@abs(net), &nbuf), n },
                net_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        if (area.height >= 4 and body.height >= 2 and body.width >= 24) {
            var ch = rows.rowRect(body, 0);
            ch = rows.right(ch, "uP&L   DAY%", 8, meta, buf);
            rows.cut(ch, "  SYM   QTY  COST->MARK", meta, buf);
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.positions[idx];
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
            const pnl = unrealizedPnl(p);
            const day = clean(p.day_change_pct);
            const pnl_st = if (pnl >= 0)
                self.profit_success_style.over(self.style)
            else
                self.loss_danger_style.over(self.style);

            var pbuf: [16]u8 = undefined;
            var dbuf: [16]u8 = undefined;
            const p_sign: []const u8 = if (pnl >= 0) "+" else "-";
            const d_arrow: []const u8 = if (day >= 0) "▲+" else "▼";
            rem = rows.rightFmt(
                rem,
                6,
                "{s}{s}{s} {s}{s}%",
                .{
                    p_sign,
                    self.currency,
                    format.compact(@abs(pnl), &pbuf),
                    d_arrow,
                    format.compact(day, &dbuf),
                },
                pnl_st,
                buf,
            );

            if (rem.width >= 18) {
                var cbuf: [16]u8 = undefined;
                var mbuf: [16]u8 = undefined;
                rem = rows.rightFmt(
                    rem,
                    6,
                    "{s}->{s}",
                    .{
                        format.compact(clean(p.avg_cost), &cbuf),
                        format.compact(clean(p.mark_price), &mbuf),
                    },
                    meta,
                    buf,
                );
            }

            const qty = clean(p.quantity);
            const side_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (qty >= 0)
                self.long_info_style.over(self.style)
            else
                self.short_warning_style.over(self.style);

            var qbuf: [16]u8 = undefined;
            var lbuf: [48]u8 = undefined;
            const q_sign: []const u8 = if (qty >= 0) "+" else "";
            const left_txt = std.fmt.bufPrint(
                &lbuf,
                "{s} {s}{s}",
                .{ p.symbol, q_sign, format.compact(qty, &qbuf) },
            ) catch p.symbol;
            rows.cut(rem, left_txt, side_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "position table renders open holdings unrealized pnl and day change" {
    var pt: PositionTable = .{
        .title = "Agri Desk Holdings",
        .positions = &.{
            .{ .symbol = "WHEAT", .quantity = 120, .avg_cost = 510, .mark_price = 528, .day_change_pct = 1.8 },
            .{ .symbol = "COCOA", .quantity = -40, .avg_cost = 98, .mark_price = 103, .day_change_pct = -2.1 },
            .{ .symbol = "OLIVE", .quantity = 85, .avg_cost = 64, .mark_price = 69, .day_change_pct = 0.9 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 2160.0), PositionTable.unrealizedPnl(pt.positions[0]), 0.01);
    try testing.expectApproxEqAbs(@as(f64, -200.0), PositionTable.unrealizedPnl(pt.positions[1]), 0.01);
    try testing.expect(pt.totalUnrealizedPnl() > 2300.0);
    try testing.expect(pt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pt.selected);
    try testing.expect(pt.handleMouse(.{ .col = 5, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    pt.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, pt, "");
    try expectRender(testing.allocator, 1, 1, PositionTable{}, "N");
}
