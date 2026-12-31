//! `CandleScanner`: multi-timeframe trend and momentum signal grid (`1m`,
//! `15m`, `1h`, `4h`, `1D`) across watched symbols with confluence score.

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

pub const CandleSignal = enum {
    strong_bull,
    bull,
    neutral,
    bear,
    strong_bear,
};

pub const ScannedSymbol = struct {
    symbol: []const u8,
    last_price: f64,
    signals: []const CandleSignal = &.{},
};

pub const CandleScanner = struct {
    title: []const u8 = "Candle Scanner",
    timeframes: []const []const u8 = &.{ "1m", "15m", "1h", "4h", "1D" },
    symbols: []const ScannedSymbol = &.{},
    selected_row: usize = 0,
    selected_tf: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bull_success_style: Style = Style.default.withFg(.green).withBold(),
    bear_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_muted_style: Style = Style.default.withDim(),
    confluence_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn confluenceScore(sym: ScannedSymbol) i32 {
        var score: i32 = 0;
        for (sym.signals) |sig| {
            score += switch (sig) {
                .strong_bull => 2,
                .bull => 1,
                .neutral => 0,
                .bear => -1,
                .strong_bear => -2,
            };
        }
        return score;
    }

    fn signalCell(sig: CandleSignal) []const u8 {
        return switch (sig) {
            .strong_bull => "▲+",
            .bull => "▲ ",
            .neutral => "• ",
            .bear => "▼ ",
            .strong_bear => "▼-",
        };
    }

    fn signalName(sig: CandleSignal) []const u8 {
        return switch (sig) {
            .strong_bull => "BULL+",
            .bull => "BULL",
            .neutral => "FLAT",
            .bear => "BEAR",
            .strong_bear => "BEAR-",
        };
    }

    fn signalStyle(self: CandleScanner, sig: CandleSignal) Style {
        return switch (sig) {
            .strong_bull, .bull => self.bull_success_style.over(self.style),
            .neutral => self.neutral_muted_style.over(self.style),
            .bear, .strong_bear => self.bear_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *CandleScanner, key: Key) bool {
        const n = self.symbols.len;
        const tf_n: usize = @max(@as(usize, 1), self.timeframes.len);
        if (!self.focused or n == 0) return false;
        const cr: usize = @min(self.selected_row, n - 1);
        const ct: usize = @min(self.selected_tf, tf_n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cr -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cr + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_tf = ct -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_tf = @min(ct + 1, tf_n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CandleScanner, event: MouseEvent, area: Rect) bool {
        const n = self.symbols.len;
        const tf_n = self.timeframes.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cr: usize = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cr -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cr + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const has_col = area.height >= 4;
            const skip: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_col));
            const body = rows.below(area, skip);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cr >= vis) cr - vis + 1 else 0;
            self.selected_row = @min(top + (event.row - body.y), n - 1);
            const lbl_w: u16 = @min(body.width, @max(@as(u16, 10), body.width / 3));
            if (tf_n > 0 and event.col >= body.x + lbl_w and body.width > lbl_w) {
                const cw: u16 = @max(@as(u16, 1), (body.width - lbl_w) / @as(u16, @intCast(tf_n)));
                self.selected_tf = @min(@as(usize, (event.col - (body.x + lbl_w)) / cw), tf_n - 1);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: CandleScanner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.symbols.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const tf_n = self.timeframes.len;
        const sr: usize = @min(self.selected_row, n - 1);
        const stf: usize = if (tf_n > 0) @min(self.selected_tf, tf_n - 1) else 0;
        const cur_sym = self.symbols[sr];
        const cur_sig: CandleSignal = if (stf < cur_sym.signals.len) cur_sym.signals[stf] else .neutral;
        const cur_score = confluenceScore(cur_sym);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const tf_lbl: []const u8 = if (tf_n > 0) self.timeframes[stf] else "-";
            const sc_sign: []const u8 = if (cur_score >= 0) "+" else "";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s}:{s} ({s}{d})",
                .{ cur_sym.symbol, tf_lbl, signalName(cur_sig), sc_sign, cur_score },
                self.signalStyle(cur_sig),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const score_w: u16 = if (body.width >= 38) 5 else 0;
        const lbl_w: u16 = @min(body.width -| score_w, @max(@as(u16, 11), (body.width -| score_w) / 3));
        const grid_w: u16 = body.width -| lbl_w -| score_w;
        const vis_tfs: usize = if (tf_n > 0 and grid_w >= 4) @min(tf_n, @as(usize, grid_w / 4)) else 0;
        const col_w: u16 = if (vis_tfs > 0) grid_w / @as(u16, @intCast(vis_tfs)) else 0;

        if (area.height >= 4 and body.height >= 2 and vis_tfs > 0) {
            rows.cut(.init(body.x, body.y, lbl_w, 1), "  SYM    LAST", meta, buf);
            var t: usize = 0;
            while (t < vis_tfs) : (t += 1) {
                const cx = body.x + lbl_w + @as(u16, @intCast(t)) * col_w;
                var hbuf: [12]u8 = undefined;
                const mark: []const u8 = if (t == stf and self.focused) "*" else "";
                const htxt = std.fmt.bufPrint(&hbuf, "{s}{s}", .{ self.timeframes[t], mark }) catch self.timeframes[t];
                rows.cut(
                    .init(cx, body.y, col_w, 1),
                    htxt,
                    if (t == stf and self.focused) self.header_style.over(self.style) else meta,
                    buf,
                );
            }
            if (score_w > 0) {
                rows.cut(.init(body.right() - score_w, body.y, score_w, 1), "SCR", meta, buf);
            }
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sr >= vis) sr - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sym = self.symbols[idx];
            const row_sel = (idx == sr) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (row_sel) "◆" else " ",
                if (row_sel) self.selected_style.over(self.style) else self.style,
            );

            if (lbl_w > 2) {
                var pbuf: [16]u8 = undefined;
                var lbuf: [32]u8 = undefined;
                const ltxt = std.fmt.bufPrint(
                    &lbuf,
                    "{s} {s}",
                    .{ sym.symbol, format.compact(clean(sym.last_price), &pbuf) },
                ) catch sym.symbol;
                rows.cut(
                    .init(body.x + 2, y, lbl_w - 2, 1),
                    ltxt,
                    if (row_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }

            var t: usize = 0;
            while (t < vis_tfs) : (t += 1) {
                const cx = body.x + lbl_w + @as(u16, @intCast(t)) * col_w;
                const sig: CandleSignal = if (t < sym.signals.len) sym.signals[t] else .neutral;
                const cell_sel = row_sel and (t == stf);
                var cbuf: [12]u8 = undefined;
                const txt = if (cell_sel)
                    std.fmt.bufPrint(&cbuf, "[{s}]", .{signalCell(sig)}) catch signalCell(sig)
                else
                    signalCell(sig);
                rows.cut(
                    .init(cx, y, col_w, 1),
                    txt,
                    if (cell_sel) self.selected_style.over(self.style) else self.signalStyle(sig),
                    buf,
                );
            }

            if (score_w > 0) {
                const sc = confluenceScore(sym);
                var sbuf: [12]u8 = undefined;
                const sign: []const u8 = if (sc >= 0) "+" else "";
                const stxt = std.fmt.bufPrint(&sbuf, "{s}{d}", .{ sign, sc }) catch "";
                const sc_st = if (sc >= 4)
                    self.confluence_accent_style.over(self.style)
                else if (sc > 0)
                    self.bull_success_style.over(self.style)
                else if (sc < 0)
                    self.bear_danger_style.over(self.style)
                else
                    meta;
                rows.cut(.init(body.right() - score_w, y, score_w, 1), stxt, sc_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "candle scanner computes multi timeframe confluence and navigates 2d grid" {
    var cs: CandleScanner = .{
        .title = "Agri Timeframe Scanner",
        .symbols = &.{
            .{ .symbol = "WHEAT", .last_price = 531, .signals = &.{ .bull, .bull, .strong_bull, .strong_bull, .bull } },
            .{ .symbol = "COCOA", .last_price = 103.5, .signals = &.{ .bear, .neutral, .bull, .bull, .strong_bull } },
            .{ .symbol = "SUGAR", .last_price = 21.4, .signals = &.{ .bear, .strong_bear, .bear, .bear, .neutral } },
        },
    };
    try testing.expectEqual(@as(i32, 7), CandleScanner.confluenceScore(cs.symbols[0]));
    try testing.expectEqual(@as(i32, -5), CandleScanner.confluenceScore(cs.symbols[2]));
    try testing.expect(cs.handleKey(.{ .code = .down }));
    try testing.expect(cs.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cs.selected_row);
    try testing.expectEqual(@as(usize, 1), cs.selected_tf);
    try testing.expect(cs.handleMouse(.{ .col = 22, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 7));
    defer buf.deinit();
    cs.render(.init(0, 0, 48, 7), &buf);
    try expectRender(testing.allocator, 0, 0, cs, "");
    try expectRender(testing.allocator, 1, 1, CandleScanner{}, "N");
}
