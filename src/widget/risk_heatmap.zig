//! `RiskHeatmap`: spot-shock vs volatility-shock 2D scenario P&L stress matrix
//! highlighting tail-risk drawdown cells and favorable shock regimes.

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

pub const RiskHeatmap = struct {
    title: []const u8 = "Risk Stress Grid",
    spot_shocks: []const []const u8 = &.{ "-10%", "-5%", "0%", "+5%", "+10%" },
    vol_shocks: []const []const u8 = &.{ "+10v", "+5v", "0v", "-5v" },
    /// Scenario P&L table (`pnl_grid[vol_row][spot_col]`).
    pnl_grid: []const []const f64 = &.{},
    unit: []const u8 = "k",
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No scenarios",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green).withBold(),
    mild_warning_style: Style = Style.default.withFg(.yellow),
    tail_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_muted_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    fn colCount(self: RiskHeatmap) usize {
        var m: usize = 0;
        for (self.pnl_grid) |r| m = @max(m, r.len);
        return m;
    }

    pub fn pnlAt(self: RiskHeatmap, r: usize, c: usize) f64 {
        if (r >= self.pnl_grid.len) return 0;
        const row = self.pnl_grid[r];
        if (c >= row.len) return 0;
        return clean(row[c]);
    }

    pub fn worstLoss(self: RiskHeatmap) f64 {
        var w: f64 = 0;
        for (self.pnl_grid) |row| {
            for (row) |v| w = @min(w, clean(v));
        }
        return w;
    }

    fn cellStyle(self: RiskHeatmap, v: f64, worst: f64) Style {
        if (v > 1e-6) return self.gain_success_style.over(self.style);
        if (v < 0 and worst < -1e-6 and v <= worst * 0.5) {
            return self.tail_danger_style.over(self.style);
        }
        if (v < -1e-6) return self.mild_warning_style.over(self.style);
        return self.neutral_muted_style.over(self.style);
    }

    pub fn handleKey(self: *RiskHeatmap, key: Key) bool {
        const rc = self.pnl_grid.len;
        const cc = self.colCount();
        if (!self.focused or rc == 0 or cc == 0) return false;
        const r = @min(self.selected_row, rc - 1);
        const c = @min(self.selected_col, cc - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(r + 1, rc - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = c -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(c + 1, cc - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RiskHeatmap, event: MouseEvent, area: Rect) bool {
        const rc = self.pnl_grid.len;
        const cc = self.colCount();
        if (rc == 0 or cc == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const has_hdr = self.show_header and area.height > 1;
        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty() or !body.contains(event.position())) return false;
        const has_col_hdr = body.height >= 3;
        const grid = rows.below(body, @intFromBool(has_col_hdr));
        if (grid.isEmpty() or !grid.contains(event.position())) return false;
        const lbl_w: u16 = @min(@as(u16, 6), grid.width / 3);
        if (event.col < grid.x + lbl_w) return false;
        const cell_w: usize = @max(@as(usize, 5), (@as(usize, grid.width - lbl_w)) / cc);
        self.selected_row = @min(@as(usize, event.row - grid.y), rc - 1);
        self.selected_col = @min(@as(usize, event.col - grid.x - lbl_w) / cell_w, cc - 1);
        return true;
    }

    pub fn render(self: RiskHeatmap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const rc = self.pnl_grid.len;
        const cc = self.colCount();
        if (rc == 0 or cc == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sr = @min(self.selected_row, rc - 1);
        const sc = @min(self.selected_col, cc - 1);
        const sv = self.pnlAt(sr, sc);
        const worst = self.worstLoss();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            const vtag = if (sr < self.vol_shocks.len) self.vol_shocks[sr] else "V";
            const stag = if (sc < self.spot_shocks.len) self.spot_shocks[sc] else "S";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}/{s}: {s}{s}{s}",
                .{
                    stag,
                    vtag,
                    if (sv >= 0) "+" else "",
                    format.compact(sv, &vbuf),
                    self.unit,
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const lbl_w: u16 = @min(@as(u16, 6), body.width / 3);
        const grid_w: u16 = body.width - lbl_w;
        if (grid_w == 0) return;

        const has_col_hdr = body.height >= 3;
        const cell_w: u16 = @intCast(@max(@as(usize, 5), @as(usize, grid_w) / cc));
        const lbl_st = self.label_style.over(self.style);

        if (has_col_hdr) {
            for (0..cc) |ci| {
                const cx_usz = @as(usize, lbl_w) + ci * @as(usize, cell_w);
                if (cx_usz >= body.width) break;
                const cname = if (ci < self.spot_shocks.len) self.spot_shocks[ci] else "";
                const avail = @min(cell_w, body.width - @as(u16, @intCast(cx_usz)));
                rows.cut(.init(body.x + @as(u16, @intCast(cx_usz)), body.y, avail, 1), cname, lbl_st, buf);
            }
        }

        const grid = rows.below(body, @intFromBool(has_col_hdr));
        if (grid.isEmpty()) return;

        const vis_r: usize = grid.height;
        const top_r: usize = if (sr >= vis_r) sr - vis_r + 1 else 0;

        var ry: u16 = 0;
        while (ry < grid.height and top_r + ry < rc) : (ry += 1) {
            const ri = top_r + ry;
            const row_y = grid.y + ry;
            const rname = if (ri < self.vol_shocks.len) self.vol_shocks[ri] else "";
            rows.cut(.init(grid.x, row_y, lbl_w, 1), rname, lbl_st, buf);

            for (0..cc) |ci| {
                const cx_usz = @as(usize, lbl_w) + ci * @as(usize, cell_w);
                if (cx_usz >= grid.width) break;
                const cx = grid.x + @as(u16, @intCast(cx_usz));
                const avail = @min(cell_w, grid.x + grid.width - cx);

                const val = self.pnlAt(ri, ci);
                const is_sel = (ri == sr and ci == sc) and self.focused;
                const st = if (is_sel) self.selected_style.over(self.style) else self.cellStyle(val, worst);

                var cbuf: [20]u8 = undefined;
                var nbuf: [16]u8 = undefined;
                const num = format.compact(val, &nbuf);
                const txt = if (is_sel)
                    std.fmt.bufPrint(&cbuf, "◆{s}{s}", .{ num, self.unit }) catch "◆"
                else
                    std.fmt.bufPrint(&cbuf, "{s}{s}{s}", .{ if (val >= 0) "+" else "", num, self.unit }) catch num;
                rows.cut(.init(cx, row_y, avail, 1), txt, st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "risk heatmap renders spot-by-vol stress P&L cells and tail loss" {
    var rh: RiskHeatmap = .{
        .title = "Coffee Hedge Stress",
        .spot_shocks = &.{ "-10%", "-5%", "0%", "+5%", "+10%" },
        .vol_shocks = &.{ "+10v", "0v", "-5v" },
        .pnl_grid = &.{
            &.{ -28, -14, -4, 9, 22 },
            &.{ -19, -8, 0, 11, 24 },
            &.{ -15, -5, 3, 13, 26 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, -28.0), rh.worstLoss(), 1e-6);
    try testing.expect(rh.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), rh.selected_col);
    try testing.expect(rh.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rh.selected_row);
    try testing.expect(rh.handleMouse(.{ .col = 14, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 6));
    defer buf.deinit();
    rh.render(.init(0, 0, 42, 6), &buf);
    try expectRender(testing.allocator, 0, 0, rh, "");
    try expectRender(testing.allocator, 1, 1, RiskHeatmap{}, "N");
}
