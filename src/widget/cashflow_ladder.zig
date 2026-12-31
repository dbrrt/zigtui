//! `CashflowLadder`: dated treasury inflows, outflows, and cumulative liquidity
//! balance bars plotted against a minimum-reserve threshold line.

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

pub const CashflowRung = struct {
    date: []const u8,
    inflow: f64 = 0,
    outflow: f64 = 0,
};

pub const CashflowLadder = struct {
    title: []const u8 = "Cashflow Ladder",
    currency: []const u8 = "$",
    opening_balance: f64 = 0,
    min_reserve: f64 = 0,
    rungs: []const CashflowRung = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No cashflows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inflow_success_style: Style = Style.default.withFg(.green),
    outflow_danger_style: Style = Style.default.withFg(.red),
    balance_accent_style: Style = Style.default.withFg(.cyan),
    breach_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn netFlow(rung: CashflowRung) f64 {
        return @max(0.0, clean(rung.inflow)) - @max(0.0, clean(rung.outflow));
    }

    pub fn closingBalanceAt(self: CashflowLadder, idx: usize) f64 {
        var bal = clean(self.opening_balance);
        if (self.rungs.len == 0) return bal;
        const limit: usize = @min(idx, self.rungs.len - 1);
        var i: usize = 0;
        while (i <= limit) : (i += 1) {
            bal += netFlow(self.rungs[i]);
        }
        return bal;
    }

    pub fn lowestBalance(self: CashflowLadder) f64 {
        if (self.rungs.len == 0) return clean(self.opening_balance);
        var bal = clean(self.opening_balance);
        var lo = bal;
        for (self.rungs) |rung| {
            bal += netFlow(rung);
            lo = @min(lo, bal);
        }
        return lo;
    }

    pub fn handleKey(self: *CashflowLadder, key: Key) bool {
        const n = self.rungs.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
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

    pub fn handleMouse(self: *CashflowLadder, event: MouseEvent, area: Rect) bool {
        const n = self.rungs.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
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

    pub fn render(self: CashflowLadder, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rungs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rsv = @max(0.0, clean(self.min_reserve));
        const lo_bal = self.lowestBalance();

        var max_bal: f64 = @max(1.0, @max(rsv, @abs(clean(self.opening_balance))));
        var run_bal = clean(self.opening_balance);
        for (self.rungs) |rg| {
            run_bal += netFlow(rg);
            max_bal = @max(max_bal, @abs(run_bal));
        }
        max_bal *= 1.1;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var lbuf: [16]u8 = undefined;
            var rbuf: [16]u8 = undefined;
            const breach = lo_bal < rsv;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "Low {s}{s} Rsv {s}{s}{s}",
                .{
                    self.currency,
                    format.compact(lo_bal, &lbuf),
                    self.currency,
                    format.compact(rsv, &rbuf),
                    if (breach) "!" else "",
                },
                if (breach) self.breach_warning_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const trk_st = self.track_style.over(self.style);
        const bal_st = self.balance_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rg = self.rungs[idx];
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
            const bal = self.closingBalanceAt(idx);
            const below_rsv = bal < rsv;

            var bbuf: [16]u8 = undefined;
            const b_sign: []const u8 = if (bal < 0) "-" else "";
            rem = rows.rightFmt(
                rem,
                4,
                "{s}{s}{s}{s}",
                .{ b_sign, self.currency, format.compact(@abs(bal), &bbuf), if (below_rsv) "!" else " " },
                if (below_rsv) self.breach_warning_style.over(self.style) else bal_st,
                buf,
            );

            if (rem.width >= 16) {
                const bw: u16 = @min(@as(u16, 12), rem.width / 2);
                const bx = rem.x + rem.width - bw;
                const fill_n: u16 = @intFromFloat(@round(std.math.clamp(@max(0.0, bal) / max_bal, 0, 1) * @as(f64, @floatFromInt(bw))));
                const rsv_col: ?u16 = if (rsv > 0 and bw > 1)
                    @as(u16, @intFromFloat(@round(std.math.clamp(rsv / max_bal, 0, 1) * @as(f64, @floatFromInt(bw - 1)))))
                else
                    null;
                const fill_st = if (below_rsv) self.breach_warning_style.over(self.style) else bal_st;
                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    if (rsv_col != null and c == rsv_col.?) {
                        _ = buf.setCell(bx + c, y, "│", self.header_style.over(self.style));
                    } else if (c < fill_n) {
                        _ = buf.setCell(bx + c, y, if (below_rsv) "▒" else "█", fill_st);
                    } else {
                        _ = buf.setCell(bx + c, y, "░", trk_st);
                    }
                }
                rem.width -= bw + 1;
            }

            const nf = netFlow(rg);
            const nf_st = if (nf >= 0)
                self.inflow_success_style.over(self.style)
            else
                self.outflow_danger_style.over(self.style);
            var nbuf: [16]u8 = undefined;
            const n_sign: []const u8 = if (nf >= 0) "+" else "-";
            rem = rows.rightFmt(
                rem,
                3,
                "{s}{s}{s}",
                .{ n_sign, self.currency, format.compact(@abs(nf), &nbuf) },
                nf_st,
                buf,
            );

            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, rg.date, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cashflow ladder computes cumulative liquidity and reserve breaches" {
    var cl: CashflowLadder = .{
        .title = "Bakery Cash Ladder",
        .opening_balance = 60000,
        .min_reserve = 50000,
        .rungs = &.{
            .{ .date = "T+1d", .inflow = 14000, .outflow = 8000 },
            .{ .date = "T+7d", .inflow = 6000, .outflow = 28000 },
            .{ .date = "T+14d", .inflow = 22000, .outflow = 9000 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 66000.0), cl.closingBalanceAt(0), 0.01);
    try testing.expectApproxEqAbs(@as(f64, 44000.0), cl.lowestBalance(), 0.01);
    try testing.expect(cl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cl.selected);
    try testing.expect(cl.handleMouse(.{ .col = 5, .row = 2, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    cl.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, cl, "");
    try expectRender(testing.allocator, 1, 1, CashflowLadder{}, "N");
}
