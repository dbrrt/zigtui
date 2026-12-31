//! `GreeksMatrix`: portfolio option-exposure grid aggregating `Delta`, `Gamma`,
//! `Vega`, and `Theta` across underlyings and expiries with net book totals.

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

pub const GreekExposure = struct {
    underlying: []const u8,
    expiry: []const u8 = "",
    delta: f64 = 0,
    gamma: f64 = 0,
    vega: f64 = 0,
    theta: f64 = 0,
};

pub const GreeksMatrix = struct {
    title: []const u8 = "Greeks Matrix",
    exposures: []const GreekExposure = &.{},
    selected_row: usize = 0,
    selected_greek: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No exposures",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pos_success_style: Style = Style.default.withFg(.green),
    neg_danger_style: Style = Style.default.withFg(.red),
    neutral_muted_style: Style = Style.default.withDim(),
    total_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const greek_names = [_][]const u8{ "Delta", "Gamma", "Vega", "Theta" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    fn greekAt(e: GreekExposure, g: usize) f64 {
        return switch (g % 4) {
            0 => clean(e.delta),
            1 => clean(e.gamma),
            2 => clean(e.vega),
            else => clean(e.theta),
        };
    }

    pub fn totals(self: GreeksMatrix) GreekExposure {
        var sum: GreekExposure = .{ .underlying = "TOTAL" };
        for (self.exposures) |e| {
            sum.delta += clean(e.delta);
            sum.gamma += clean(e.gamma);
            sum.vega += clean(e.vega);
            sum.theta += clean(e.theta);
        }
        return sum;
    }

    fn valueStyle(self: GreeksMatrix, v: f64) Style {
        if (v > 1e-6) return self.pos_success_style.over(self.style);
        if (v < -1e-6) return self.neg_danger_style.over(self.style);
        return self.neutral_muted_style.over(self.style);
    }

    pub fn handleKey(self: *GreeksMatrix, key: Key) bool {
        const n = self.exposures.len;
        if (!self.focused or n == 0) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        const cur_g: usize = @min(self.selected_greek, 3);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_greek = cur_g -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_greek = @min(cur_g + 1, 3);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *GreeksMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.exposures.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_r = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const has_cols = area.height >= 4;
            const skip: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_cols));
            const body = rows.below(area, skip);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_r >= vis) cur_r - vis + 1 else 0;
            self.selected_row = @min(top + (event.row - body.y), n - 1);
            const lbl_w: u16 = @min(body.width, @max(@as(u16, 6), body.width / 3));
            if (event.col >= body.x + lbl_w and body.width > lbl_w) {
                const gw: u16 = @max(@as(u16, 1), (body.width - lbl_w) / 4);
                self.selected_greek = @min(@as(usize, (event.col - (body.x + lbl_w)) / gw), 3);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: GreeksMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.exposures.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r = @min(self.selected_row, n - 1);
        const sel_g = @min(self.selected_greek, 3);
        const tot = self.totals();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var dbuf: [16]u8 = undefined;
            var tbuf: [16]u8 = undefined;
            const d_sign: []const u8 = if (tot.delta >= 0) "+" else "";
            const t_sign: []const u8 = if (tot.theta >= 0) "+" else "";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "Net D:{s}{s} Th:{s}{s}",
                .{
                    d_sign,
                    format.compact(tot.delta, &dbuf),
                    t_sign,
                    format.compact(tot.theta, &tbuf),
                },
                self.total_accent_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const lbl_w: u16 = @min(body.width, @max(@as(u16, 8), body.width / 3));
        const rem_w: u16 = body.width -| lbl_w;
        const col_w: u16 = rem_w / 4;

        if (area.height >= 4 and body.height >= 2 and col_w >= 4) {
            rows.cut(.init(body.x, body.y, lbl_w, 1), "  BOOK/EXP", meta, buf);
            var g: usize = 0;
            while (g < 4) : (g += 1) {
                const gx = body.x + lbl_w + @as(u16, @intCast(g)) * col_w;
                var hbuf: [16]u8 = undefined;
                const mark: []const u8 = if (g == sel_g and self.focused) "*" else "";
                const htxt = std.fmt.bufPrint(&hbuf, "{s}{s}", .{ greek_names[g], mark }) catch greek_names[g];
                rows.cut(
                    .init(gx, body.y, col_w, 1),
                    htxt,
                    if (g == sel_g and self.focused) self.header_style.over(self.style) else meta,
                    buf,
                );
            }
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const reserve_tot = body.height > 2 and n + 1 <= body.height;
        const rows_h: u16 = if (reserve_tot) body.height - 1 else body.height;
        const vis: usize = rows_h;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < rows_h and top + r < n) : (r += 1) {
            const idx = top + r;
            const e = self.exposures[idx];
            const row_sel = (idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (row_sel) "◆" else " ",
                if (row_sel) self.selected_style.over(self.style) else self.style,
            );

            if (lbl_w > 2) {
                var nbuf: [32]u8 = undefined;
                const lbl = if (e.expiry.len > 0)
                    std.fmt.bufPrint(&nbuf, "{s} {s}", .{ e.underlying, e.expiry }) catch e.underlying
                else
                    e.underlying;
                rows.cut(
                    .init(body.x + 2, y, lbl_w - 2, 1),
                    lbl,
                    if (row_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }

            if (col_w >= 3) {
                var g: usize = 0;
                while (g < 4) : (g += 1) {
                    const gx = body.x + lbl_w + @as(u16, @intCast(g)) * col_w;
                    const val = greekAt(e, g);
                    const cell_sel = row_sel and (g == sel_g);
                    var vbuf: [16]u8 = undefined;
                    var cbuf: [24]u8 = undefined;
                    const sign: []const u8 = if (val >= 0) "+" else "";
                    const txt = if (cell_sel)
                        std.fmt.bufPrint(&cbuf, "[{s}{s}]", .{ sign, format.compact(val, &vbuf) }) catch ""
                    else
                        std.fmt.bufPrint(&cbuf, "{s}{s}", .{ sign, format.compact(val, &vbuf) }) catch "";
                    rows.cut(
                        .init(gx, y, col_w, 1),
                        txt,
                        if (cell_sel) self.selected_style.over(self.style) else self.valueStyle(val),
                        buf,
                    );
                }
            }
        }

        if (reserve_tot) {
            const ty = body.y + rows_h;
            const tot_st = self.total_accent_style.over(self.style);
            rows.cut(.init(body.x, ty, lbl_w, 1), "  TOTAL", tot_st, buf);
            if (col_w >= 3) {
                var g: usize = 0;
                while (g < 4) : (g += 1) {
                    const gx = body.x + lbl_w + @as(u16, @intCast(g)) * col_w;
                    const val = greekAt(tot, g);
                    var vbuf: [16]u8 = undefined;
                    var cbuf: [24]u8 = undefined;
                    const sign: []const u8 = if (val >= 0) "+" else "";
                    const txt = std.fmt.bufPrint(&cbuf, "{s}{s}", .{ sign, format.compact(val, &vbuf) }) catch "";
                    rows.cut(.init(gx, ty, col_w, 1), txt, tot_st, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "greeks matrix aggregates delta gamma vega theta and navigates 2d cursor" {
    var gm: GreeksMatrix = .{
        .title = "Agri Options Book",
        .exposures = &.{
            .{ .underlying = "WHT", .expiry = "30D", .delta = 85, .gamma = 4.2, .vega = 120, .theta = -24 },
            .{ .underlying = "CRN", .expiry = "60D", .delta = -32, .gamma = 1.8, .vega = 75, .theta = -15 },
            .{ .underlying = "CCK", .expiry = "45D", .delta = 48, .gamma = -2.1, .vega = -40, .theta = 11 },
        },
    };
    const tot = gm.totals();
    try testing.expectApproxEqAbs(@as(f64, 101.0), tot.delta, 0.01);
    try testing.expectApproxEqAbs(@as(f64, -28.0), tot.theta, 0.01);
    try testing.expect(gm.handleKey(.{ .code = .down }));
    try testing.expect(gm.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), gm.selected_row);
    try testing.expectEqual(@as(usize, 1), gm.selected_greek);
    try testing.expect(gm.handleMouse(.{ .col = 30, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 7));
    defer buf.deinit();
    gm.render(.init(0, 0, 48, 7), &buf);
    try expectRender(testing.allocator, 0, 0, gm, "");
    try expectRender(testing.allocator, 1, 1, GreeksMatrix{}, "N");
}
