//! `TaxLotList`: per-acquisition tax lot breakdown showing holding period,
//! short-term vs long-term status, unrealized gain/loss, and harvestable loss.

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

pub const TaxLot = struct {
    acquired_date: []const u8,
    symbol: []const u8,
    quantity: f64,
    cost_basis: f64,
    mark_price: f64,
    days_held: u32 = 0,
};

pub const TaxLotList = struct {
    title: []const u8 = "Tax Lots",
    currency: []const u8 = "$",
    long_term_days: u32 = 365,
    lots: []const TaxLot = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No tax lots",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green),
    harvest_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    long_info_style: Style = Style.default.withFg(.magenta),
    short_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn isLongTerm(self: TaxLotList, lot: TaxLot) bool {
        return lot.days_held >= @max(@as(u32, 1), self.long_term_days);
    }

    pub fn lotGainLoss(lot: TaxLot) f64 {
        return @max(0.0, clean(lot.quantity)) * (clean(lot.mark_price) - clean(lot.cost_basis));
    }

    pub fn harvestableLoss(self: TaxLotList) f64 {
        var acc: f64 = 0;
        for (self.lots) |lot| {
            const gl = lotGainLoss(lot);
            if (gl < 0) acc += -gl;
        }
        return acc;
    }

    pub fn handleKey(self: *TaxLotList, key: Key) bool {
        const n = self.lots.len;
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

    pub fn handleMouse(self: *TaxLotList, event: MouseEvent, area: Rect) bool {
        const n = self.lots.len;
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

    pub fn render(self: TaxLotList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const harv = self.harvestableLoss();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "Harv -{s}{s} ({d} lots)",
                .{ self.currency, format.compact(harv, &hbuf), n },
                if (harv > 0) self.harvest_accent_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lot = self.lots[idx];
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
            const gl = lotGainLoss(lot);
            const is_harv = gl < -1e-6;
            const gl_st = if (is_harv)
                self.harvest_accent_style.over(self.style)
            else
                self.gain_success_style.over(self.style);

            var gbuf: [16]u8 = undefined;
            const sign: []const u8 = if (gl >= 0) "+" else "-";
            const tag: []const u8 = if (is_harv) "HARV" else "GAIN";
            rem = rows.rightFmt(
                rem,
                4,
                "{s}{s}{s} {s}",
                .{ sign, self.currency, format.compact(@abs(gl), &gbuf), tag },
                gl_st,
                buf,
            );

            if (rem.width >= 16) {
                const lt = self.isLongTerm(lot);
                const term_st = if (lt)
                    self.long_info_style.over(self.style)
                else
                    self.short_warning_style.over(self.style);
                rem = rows.rightFmt(
                    rem,
                    4,
                    "[{s} {d}d]",
                    .{ if (lt) "LT" else "ST", lot.days_held },
                    term_st,
                    buf,
                );
            }

            var qbuf: [16]u8 = undefined;
            var lbuf: [48]u8 = undefined;
            const left_txt = std.fmt.bufPrint(
                &lbuf,
                "{s} {s} x{s}",
                .{ lot.acquired_date, lot.symbol, format.compact(@max(0.0, clean(lot.quantity)), &qbuf) },
            ) catch lot.symbol;
            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, left_txt, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tax lot list identifies long term lots and sums harvestable losses" {
    var tl: TaxLotList = .{
        .title = "Pantry Tax Lots",
        .lots = &.{
            .{ .acquired_date = "2024-01", .symbol = "WHT", .quantity = 50, .cost_basis = 540, .mark_price = 524, .days_held = 430 },
            .{ .acquired_date = "2024-11", .symbol = "CCK", .quantity = 30, .cost_basis = 92, .mark_price = 104, .days_held = 128 },
            .{ .acquired_date = "2025-01", .symbol = "OLV", .quantity = 40, .cost_basis = 72, .mark_price = 66, .days_held = 62 },
        },
    };
    try testing.expect(tl.isLongTerm(tl.lots[0]));
    try testing.expect(!tl.isLongTerm(tl.lots[1]));
    try testing.expectApproxEqAbs(@as(f64, 1040.0), tl.harvestableLoss(), 0.01);
    try testing.expect(tl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tl.selected);
    try testing.expect(tl.handleMouse(.{ .col = 5, .row = 2, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    tl.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, tl, "");
    try expectRender(testing.allocator, 1, 1, TaxLotList{}, "N");
}
