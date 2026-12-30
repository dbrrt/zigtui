//! `ChordMatrix`: directed category-to-category flow matrix with heat-shaded
//! cells, outbound row bars, inbound column totals, and 2D cursor readout.

const bars = @import("../bars.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ChordMatrix = struct {
    labels: []const []const u8 = &.{},
    /// Row-major `labels.len * labels.len` directed flows (`from * n + to`).
    flows: []const f64 = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_totals: bool = true,
    empty_text: []const u8 = "No flows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_accent_style: Style = Style.default.withFg(.cyan),
    mid_success_style: Style = Style.default.withFg(.green),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_dim = 16;
    const cell_w: u16 = 5;

    fn cleanVal(v: f64) f64 {
        if (!std.math.isFinite(v) or !(v > 0)) return 0;
        return @min(v, 1e11);
    }

    fn dim(self: ChordMatrix) usize {
        return @min(self.labels.len, max_dim);
    }

    fn flowAt(self: ChordMatrix, n: usize, r: usize, c: usize) f64 {
        const idx = r * n + c;
        if (idx >= self.flows.len) return 0;
        return cleanVal(self.flows[idx]);
    }

    fn labelWidth(self: ChordMatrix, n: usize, width: u16) u16 {
        var w: u16 = 4;
        for (self.labels[0..n]) |lbl| w = @max(w, text_mod.width(lbl));
        return @min(w, @max(@as(u16, 4), width / 4));
    }

    pub fn handleKey(self: *ChordMatrix, key: Key) bool {
        const n = self.dim();
        if (!self.focused or n == 0) return false;
        const r = @min(self.selected_row, n - 1);
        const c = @min(self.selected_col, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(r + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = c -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(c + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ChordMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.dim();
        if (n == 0 or area.height < 2 or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        if (event.row <= area.y) return false;
        const r: usize = event.row - area.y - 1;
        if (r >= n) return false;
        const lw = self.labelWidth(n, area.width) +| 1;
        if (event.col < area.x +| lw) return false;
        const c: usize = (event.col - (area.x + lw)) / (cell_w + 1);
        if (c >= n) return false;
        self.selected_row = r;
        self.selected_col = c;
        return true;
    }

    pub fn render(self: ChordMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const n = self.dim();
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var row_sums = [_]f64{0} ** max_dim;
        var col_sums = [_]f64{0} ** max_dim;
        var max_cell: f64 = 0;
        var max_row_sum: f64 = 0;
        var r: usize = 0;
        while (r < n) : (r += 1) {
            var c: usize = 0;
            while (c < n) : (c += 1) {
                const v = self.flowAt(n, r, c);
                row_sums[r] += v;
                col_sums[c] += v;
                max_cell = @max(max_cell, v);
            }
            max_row_sum = @max(max_row_sum, row_sums[r]);
        }

        const sel_r = @min(self.selected_row, n - 1);
        const sel_c = @min(self.selected_col, n - 1);
        const lw = self.labelWidth(n, area.width);

        // Header row.
        var hdr = rows.rowRect(area, 0);
        hdr = rows.column(hdr, "from", @min(lw, hdr.width), meta, buf);
        var hc: usize = 0;
        while (hc < n and hdr.width >= cell_w) : (hc += 1) {
            hdr = rows.number(hdr, self.labels[hc], cell_w, self.header_style.over(self.style), buf);
        }
        if (self.show_totals and hdr.width >= 5) {
            rows.cut(hdr, " Σout", meta, buf);
        }
        if (area.height == 1) return;

        const has_col_totals = self.show_totals and area.height >= n + 2;
        const body_rows = @min(n, area.height - 1 - @intFromBool(has_col_totals));

        var ri: usize = 0;
        while (ri < body_rows) : (ri += 1) {
            var rr = rows.rowRect(area, 1 + ri);
            rr = rows.column(rr, self.labels[ri], @min(lw, rr.width), self.header_style.over(self.style), buf);
            var ci: usize = 0;
            while (ci < n and rr.width >= cell_w) : (ci += 1) {
                const v = self.flowAt(n, ri, ci);
                const active = ri == sel_r and ci == sel_c and self.focused;
                var vbuf: [32]u8 = undefined;
                const txt: []const u8 = if (v == 0) "·" else format.compact(v, &vbuf);
                const ratio = if (max_cell > 0) v / max_cell else 0;
                const cell_st = if (active)
                    self.selected_style.over(self.style)
                else if (v == 0)
                    meta
                else if (ratio >= 0.66)
                    self.high_warning_style.over(self.style)
                else if (ratio >= 0.33)
                    self.mid_success_style.over(self.style)
                else
                    self.low_accent_style.over(self.style);
                if (active) buf.fill(rows.first(rr, cell_w), " ", cell_st);
                rr = rows.number(rr, txt, cell_w, cell_st, buf);
            }
            if (self.show_totals and rr.width >= 5) {
                var sbuf: [32]u8 = undefined;
                rr = rows.number(rr, format.compact(row_sums[ri], &sbuf), 5, meta, buf);
                if (rr.width >= 2 and max_row_sum > 0) {
                    const bar_lane = rows.first(rr, @min(@as(u16, 6), rr.width));
                    const eighths: u32 = @intFromFloat(@round((row_sums[ri] / max_row_sum) * @as(f64, @floatFromInt(@as(u32, bar_lane.width) * 8))));
                    bars.draw(buf, bar_lane, .right, 0, eighths, self.low_accent_style.over(self.style));
                }
            }
        }

        if (has_col_totals) {
            var foot = rows.rowRect(area, 1 + body_rows);
            foot = rows.column(foot, "Σin", @min(lw, foot.width), meta, buf);
            var ci: usize = 0;
            while (ci < n and foot.width >= cell_w) : (ci += 1) {
                var cbuf: [32]u8 = undefined;
                foot = rows.number(foot, format.compact(col_sums[ci], &cbuf), cell_w, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "chord matrix renders directed flows, row bars, column totals and navigates" {
    var cm: ChordMatrix = .{
        .labels = &.{ "bar", "pass", "patio" },
        .flows = &.{
            0,  18, 6,
            4,  0,  24,
            10, 8,  0,
        },
    };
    try expectRender(
        testing.allocator,
        36,
        5,
        cm,
        \\from    bar  pass patio  Σout
        \\bar       ·    18     6    24 █████▏
        \\pass      4     ·    24    28 ██████
        \\patio    10     8     ·    18 ███▉
        \\Σin      14    26    30
        ,
    );
    try testing.expect(cm.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cm.selected_col);
    try testing.expect(cm.handleMouse(.{ .col = 14, .row = 2, .button = .left, .action = .press }, .init(0, 0, 36, 5)));
    try testing.expectEqual(@as(usize, 1), cm.selected_row);
    try expectRender(testing.allocator, 0, 0, cm, "");
    try expectRender(testing.allocator, 1, 1, ChordMatrix{}, "N");
}
