//! `FxCrossMatrix`: currency-pair cross-rate matrix (`USD`, `EUR`, `JPY`,
//! `GBP`, `CHF`, etc.) with 24-hour basis-point direction shading and 2D cursor.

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

pub const FxCrossMatrix = struct {
    title: []const u8 = "FX Cross Matrix",
    currencies: []const []const u8 = &.{},
    /// Units of currency `i` per 1 USD (so `base -> quote` is `usd_rates[quote] / usd_rates[base]`).
    usd_rates: []const f64 = &.{},
    /// 24h strength of currency `i` vs USD in basis points (`pair bps = bps[base] - bps[quote]`).
    usd_change_bps: []const f64 = &.{},
    selected_base: usize = 0,
    selected_quote: usize = 1,
    show_header: bool = true,
    empty_text: []const u8 = "No currencies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green),
    down_danger_style: Style = Style.default.withFg(.red),
    diag_muted_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanRate(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 1e-9) std.math.clamp(v, 1e-6, 1e9) else 1.0;
    }

    fn cleanBps(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    pub fn pairCount(self: FxCrossMatrix) usize {
        return @min(self.currencies.len, self.usd_rates.len);
    }

    pub fn crossRate(self: FxCrossMatrix, base: usize, quote: usize) f64 {
        const n = self.pairCount();
        if (n == 0 or base >= n or quote >= n) return 1.0;
        if (base == quote) return 1.0;
        return cleanRate(self.usd_rates[quote]) / cleanRate(self.usd_rates[base]);
    }

    pub fn pairChangeBps(self: FxCrossMatrix, base: usize, quote: usize) f64 {
        const n = self.pairCount();
        if (n == 0 or base >= n or quote >= n or base == quote) return 0;
        const b = if (base < self.usd_change_bps.len) cleanBps(self.usd_change_bps[base]) else 0;
        const q = if (quote < self.usd_change_bps.len) cleanBps(self.usd_change_bps[quote]) else 0;
        return b - q;
    }

    pub fn handleKey(self: *FxCrossMatrix, key: Key) bool {
        const n = self.pairCount();
        if (!self.focused or n == 0) return false;
        const cb: usize = @min(self.selected_base, n - 1);
        const cq: usize = @min(self.selected_quote, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_base = cb -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_base = @min(cb + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_quote = cq -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_quote = @min(cq + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FxCrossMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.pairCount();
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cb: usize = @min(self.selected_base, n - 1);
        if (event.action == .scroll_up) {
            self.selected_base = cb -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_base = @min(cb + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const has_col = area.height >= 4;
            const skip: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_col));
            const body = rows.below(area, skip);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cb >= vis) cb - vis + 1 else 0;
            self.selected_base = @min(top + (event.row - body.y), n - 1);
            const lbl_w: u16 = @min(body.width, 6);
            if (event.col >= body.x + lbl_w and body.width > lbl_w) {
                const cw: u16 = @max(@as(u16, 1), (body.width - lbl_w) / @as(u16, @intCast(n)));
                self.selected_quote = @min(@as(usize, (event.col - (body.x + lbl_w)) / cw), n - 1);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: FxCrossMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pairCount();
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sb: usize = @min(self.selected_base, n - 1);
        const sq: usize = @min(self.selected_quote, n - 1);
        const rate = self.crossRate(sb, sq);
        const bps = self.pairChangeBps(sb, sq);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [16]u8 = undefined;
            var bbuf: [16]u8 = undefined;
            const p_st = if (bps > 0)
                self.up_success_style.over(self.style)
            else if (bps < 0)
                self.down_danger_style.over(self.style)
            else
                meta;
            const sign: []const u8 = if (bps >= 0) "+" else "";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}/{s} {s} ({s}{s}bp)",
                .{
                    self.currencies[sb],
                    self.currencies[sq],
                    format.compact(rate, &rbuf),
                    sign,
                    format.compact(bps, &bbuf),
                },
                p_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const lbl_w: u16 = @min(body.width, 6);
        const rem_w: u16 = body.width -| lbl_w;
        const max_cols: usize = if (rem_w >= 5) @min(n, @as(usize, rem_w / 5)) else @min(n, 1);
        const col_w: u16 = if (max_cols > 0) rem_w / @as(u16, @intCast(max_cols)) else 0;
        const left_col: usize = if (sq >= max_cols and max_cols > 0) sq - max_cols + 1 else 0;

        if (area.height >= 4 and body.height >= 2 and col_w >= 3) {
            rows.cut(.init(body.x, body.y, lbl_w, 1), "  B\\Q", meta, buf);
            var c: usize = 0;
            while (c < max_cols and left_col + c < n) : (c += 1) {
                const qi = left_col + c;
                const cx = body.x + lbl_w + @as(u16, @intCast(c)) * col_w;
                var hbuf: [16]u8 = undefined;
                const mark: []const u8 = if (qi == sq and self.focused) "*" else "";
                const htxt = std.fmt.bufPrint(&hbuf, "{s}{s}", .{ self.currencies[qi], mark }) catch self.currencies[qi];
                rows.cut(
                    .init(cx, body.y, col_w, 1),
                    htxt,
                    if (qi == sq and self.focused) self.header_style.over(self.style) else meta,
                    buf,
                );
            }
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sb >= vis) sb - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const bi = top + r;
            const row_sel = (bi == sb) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (row_sel) "◆" else " ",
                if (row_sel) self.selected_style.over(self.style) else self.style,
            );
            if (lbl_w > 2) {
                rows.cut(
                    .init(body.x + 2, y, lbl_w - 2, 1),
                    self.currencies[bi],
                    if (row_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }

            if (col_w >= 3) {
                var c: usize = 0;
                while (c < max_cols and left_col + c < n) : (c += 1) {
                    const qi = left_col + c;
                    const cx = body.x + lbl_w + @as(u16, @intCast(c)) * col_w;
                    const cell_sel = row_sel and (qi == sq);
                    if (bi == qi) {
                        rows.cut(
                            .init(cx, y, col_w, 1),
                            if (cell_sel) "[1.0]" else "  -  ",
                            if (cell_sel) self.selected_style.over(self.style) else self.diag_muted_style.over(self.style),
                            buf,
                        );
                    } else {
                        const cr = self.crossRate(bi, qi);
                        const cb = self.pairChangeBps(bi, qi);
                        var vbuf: [16]u8 = undefined;
                        var cbuf: [24]u8 = undefined;
                        const dir: []const u8 = if (cb > 0) "+" else if (cb < 0) "-" else " ";
                        const txt = if (cell_sel)
                            std.fmt.bufPrint(&cbuf, "[{s}]", .{format.compact(cr, &vbuf)}) catch ""
                        else
                            std.fmt.bufPrint(&cbuf, "{s}{s}", .{ dir, format.compact(cr, &vbuf) }) catch "";
                        const st = if (cell_sel)
                            self.selected_style.over(self.style)
                        else if (cb > 0)
                            self.up_success_style.over(self.style)
                        else if (cb < 0)
                            self.down_danger_style.over(self.style)
                        else
                            meta;
                        rows.cut(.init(cx, y, col_w, 1), txt, st, buf);
                    }
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fx cross matrix computes cross rates and navigates base and quote pairs" {
    var fx: FxCrossMatrix = .{
        .title = "Import FX Crosses",
        .currencies = &.{ "USD", "EUR", "JPY", "GBP", "CHF" },
        .usd_rates = &.{ 1.0, 0.92, 154.0, 0.79, 0.88 },
        .usd_change_bps = &.{ 0, 18, -34, 11, 9 },
    };
    try testing.expectApproxEqAbs(@as(f64, 0.92), fx.crossRate(0, 1), 0.001);
    try testing.expect(fx.crossRate(1, 0) > 1.08);
    try testing.expectApproxEqAbs(@as(f64, 18.0), fx.pairChangeBps(1, 0), 0.01);
    try testing.expect(fx.handleKey(.{ .code = .down }));
    try testing.expect(fx.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), fx.selected_base);
    try testing.expectEqual(@as(usize, 2), fx.selected_quote);
    try testing.expect(fx.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 46, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 46, 7));
    defer buf.deinit();
    fx.render(.init(0, 0, 46, 7), &buf);
    try expectRender(testing.allocator, 0, 0, fx, "");
    try expectRender(testing.allocator, 1, 1, FxCrossMatrix{}, "N");
}
