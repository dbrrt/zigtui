//! `PointFigureChart`: classic `X` (rising) and `O` (falling) reversal columns
//! condensing multi-week price swings into support and resistance breakouts.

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

pub const PnfColumn = struct {
    low_box: i32,
    high_box: i32,
    rising: bool,
};

pub const PointFigureChart = struct {
    title: []const u8 = "Point & Figure",
    prices: []const f64 = &.{},
    box_size: f64 = 1.0,
    reversal_boxes: usize = 3,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No columns",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    x_success_style: Style = Style.default.withFg(.green).withBold(),
    o_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_cols: usize = 48;

    fn cleanPrice(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn effectiveBox(self: PointFigureChart) struct { base: f64, box: f64 } {
        if (self.prices.len == 0) return .{ .base = 0, .box = 1 };
        var p_lo = cleanPrice(self.prices[0]);
        var p_hi = p_lo;
        for (self.prices) |raw| {
            const p = cleanPrice(raw);
            p_lo = @min(p_lo, p);
            p_hi = @max(p_hi, p);
        }
        const raw_box = if (std.math.isFinite(self.box_size) and self.box_size > 0) self.box_size else 1.0;
        const box = @max(@max(1e-4, raw_box), (p_hi - p_lo) / 64.0);
        return .{ .base = p_lo, .box = box };
    }

    pub fn buildColumns(self: PointFigureChart, out: *[max_cols]PnfColumn) usize {
        if (self.prices.len == 0) return 0;
        const cfg = self.effectiveBox();
        const rev: i32 = @intCast(std.math.clamp(self.reversal_boxes, 1, 10));

        const boxOf = struct {
            fn f(p: f64, base: f64, b: f64) i32 {
                return @intFromFloat(@floor(std.math.clamp((p - base) / b, -1000, 1000)));
            }
        }.f;

        const first_b = boxOf(cleanPrice(self.prices[0]), cfg.base, cfg.box);
        out[0] = .{ .low_box = first_b, .high_box = first_b, .rising = true };
        var col_cnt: usize = 1;
        var initialized_dir = false;

        for (self.prices[1..]) |raw| {
            const b = boxOf(cleanPrice(raw), cfg.base, cfg.box);
            var cur = &out[col_cnt - 1];
            if (!initialized_dir) {
                if (b > cur.high_box) {
                    cur.high_box = b;
                    cur.rising = true;
                    initialized_dir = true;
                } else if (b < cur.low_box) {
                    cur.low_box = b;
                    cur.rising = false;
                    initialized_dir = true;
                }
                continue;
            }
            if (cur.rising) {
                if (b > cur.high_box) {
                    cur.high_box = b;
                } else if (cur.high_box - b >= rev and col_cnt < max_cols) {
                    out[col_cnt] = .{
                        .low_box = b,
                        .high_box = cur.high_box - 1,
                        .rising = false,
                    };
                    col_cnt += 1;
                }
            } else {
                if (b < cur.low_box) {
                    cur.low_box = b;
                } else if (b - cur.low_box >= rev and col_cnt < max_cols) {
                    out[col_cnt] = .{
                        .low_box = cur.low_box + 1,
                        .high_box = b,
                        .rising = true,
                    };
                    col_cnt += 1;
                }
            }
        }
        return col_cnt;
    }

    pub fn handleKey(self: *PointFigureChart, key: Key) bool {
        var cols: [max_cols]PnfColumn = undefined;
        const n = self.buildColumns(&cols);
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PointFigureChart, event: MouseEvent, area: Rect) bool {
        var cols: [max_cols]PnfColumn = undefined;
        const n = self.buildColumns(&cols);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const rel: usize = event.col - area.x;
        self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
        return true;
    }

    pub fn render(self: PointFigureChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var cols: [max_cols]PnfColumn = undefined;
        const n = self.buildColumns(&cols);
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cfg = self.effectiveBox();
        var min_b = cols[0].low_box;
        var max_b = cols[0].high_box;
        for (cols[0..n]) |c| {
            min_b = @min(min_b, c.low_box);
            max_b = @max(max_b, c.high_box);
        }
        const box_span: f64 = @floatFromInt(@max(1, max_b - min_b));

        const sel = @min(self.selected, n - 1);
        const sc = cols[sel];
        const sc_lo_p = cfg.base + @as(f64, @floatFromInt(sc.low_box)) * cfg.box;
        const sc_hi_p = cfg.base + @as(f64, @floatFromInt(sc.high_box)) * cfg.box;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var lbuf: [20]u8 = undefined;
            var hbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "C{d} {s} {s}..{s}",
                .{
                    sel + 1,
                    if (sc.rising) "X" else "O",
                    format.compact(sc_lo_p, &lbuf),
                    format.compact(sc_hi_p, &hbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const vis: usize = @min(n, @as(usize, plot.width));
        const start_idx: usize = if (sel >= vis) sel - vis + 1 else 0;
        const step_x: usize = @max(@as(usize, 1), @as(usize, plot.width) / vis);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        const x_st = self.x_success_style.over(self.style);
        const o_st = self.o_danger_style.over(self.style);

        for (0..vis) |vi| {
            const ci = start_idx + vi;
            const c = cols[ci];
            const x0_usz = vi * step_x;
            if (x0_usz >= plot.width) break;
            const cx = plot.x + @as(u16, @intCast(x0_usz));

            const ny_hi = std.math.clamp(@as(f64, @floatFromInt(c.high_box - min_b)) / box_span, 0, 1);
            const ny_lo = std.math.clamp(@as(f64, @floatFromInt(c.low_box - min_b)) / box_span, 0, 1);
            const y_top: u16 = @intFromFloat(@round((1.0 - ny_hi) * h_max));
            const y_bot: u16 = @intFromFloat(@round((1.0 - ny_lo) * h_max));

            const glyph = if (c.rising) "X" else "O";
            const st = if (c.rising) x_st else o_st;
            var ry: u16 = y_top;
            while (ry <= y_bot and ry < plot.height) : (ry += 1) {
                _ = buf.setCell(cx, plot.y + ry, glyph, st);
            }

            if (ci == sel and self.focused) {
                const tip_y = if (c.rising) y_top else @min(y_bot, plot.height - 1);
                _ = buf.setCell(cx, plot.y + tip_y, "◆", self.selected_style.over(self.style));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "point and figure chart condenses price reversals into X and O columns" {
    var pnf: PointFigureChart = .{
        .title = "Olive Oil P&F",
        .box_size = 1.0,
        .reversal_boxes = 3,
        .prices = &.{ 50, 52, 55, 54, 51, 49, 53, 57, 53, 50 },
    };
    var cols: [PointFigureChart.max_cols]PnfColumn = undefined;
    try testing.expect(pnf.buildColumns(&cols) >= 3);
    try testing.expect(pnf.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), pnf.selected);
    try testing.expect(pnf.handleMouse(.{ .col = 12, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 7));
    defer buf.deinit();
    pnf.render(.init(0, 0, 36, 7), &buf);
    try expectRender(testing.allocator, 0, 0, pnf, "");
    try expectRender(testing.allocator, 1, 1, PointFigureChart{}, "N");
}
