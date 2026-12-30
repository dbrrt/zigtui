//! `ContourPlot`: 2D scalar field rendered with quantized elevation bands,
//! isoline ridge markers, and a 2D cursor readout.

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

pub const ContourPlot = struct {
    title: []const u8 = "Contour",
    /// Row-major scalar samples (`row * cols + col`).
    values: []const f64 = &.{},
    cols: usize = 0,
    levels: u8 = 5,
    cursor_col: usize = 0,
    cursor_row: usize = 0,
    show_header: bool = true,
    show_isolines: bool = true,
    empty_text: []const u8 = "No grid data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    peak_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const bands = [_][]const u8{ "·", "░", "▒", "▓", "█" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn gridCols(self: ContourPlot) usize {
        if (self.values.len == 0 or self.cols == 0) return 0;
        return @min(self.cols, self.values.len);
    }

    pub fn gridRows(self: ContourPlot) usize {
        const c = self.gridCols();
        if (c == 0) return 0;
        return self.values.len / c;
    }

    fn sampleAt(self: ContourPlot, r: usize, c: usize) f64 {
        const cols = self.gridCols();
        const idx = r *| cols +| c;
        if (idx >= self.values.len) return 0;
        return clean(self.values[idx]);
    }

    pub fn handleKey(self: *ContourPlot, key: Key) bool {
        const gc = self.gridCols();
        const gr = self.gridRows();
        if (!self.focused or gc == 0 or gr == 0) return false;
        const cc = @min(self.cursor_col, gc - 1);
        const cr = @min(self.cursor_row, gr - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.cursor_col = cc -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.cursor_col = @min(cc + 1, gc - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.cursor_row = cr -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.cursor_row = @min(cr + 1, gr - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ContourPlot, event: MouseEvent, area: Rect) bool {
        const gc = self.gridCols();
        const gr = self.gridRows();
        if (gc == 0 or gr == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const hdr: u16 = @intFromBool(self.show_header and area.height > 1);
        const plot = rows.below(area, hdr);
        if (plot.isEmpty() or !plot.contains(event.position())) return false;
        if (event.isLeft(.press) or event.action == .drag) {
            const rel_x: usize = event.col - plot.x;
            const rel_y: usize = event.row - plot.y;
            self.cursor_col = @min((rel_x * gc) / @as(usize, plot.width), gc - 1);
            self.cursor_row = @min((rel_y * gr) / @as(usize, plot.height), gr - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ContourPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const gc = self.gridCols();
        const gr = self.gridRows();
        if (gc == 0 or gr == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo = self.sampleAt(0, 0);
        var hi = lo;
        for (0..gr) |r| {
            for (0..gc) |c| {
                const v = self.sampleAt(r, c);
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        const span = if (hi - lo > 1e-9) hi - lo else 1.0;
        const cc = @min(self.cursor_col, gc - 1);
        const cr = @min(self.cursor_row, gr - 1);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "({d},{d}) z={s}",
                .{ cc, cr, format.compact(self.sampleAt(cr, cc), &vbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;
        const lvls: usize = @max(@as(usize, 2), @min(@as(usize, self.levels), 16));

        const cur_px: u16 = plot.x + @as(u16, @intCast(@min((cc * @as(usize, plot.width)) / gc, plot.width - 1)));
        const cur_py: u16 = plot.y + @as(u16, @intCast(@min((cr * @as(usize, plot.height)) / gr, plot.height - 1)));

        var py: u16 = 0;
        while (py < plot.height) : (py += 1) {
            const sr = @min((@as(usize, py) * gr) / @as(usize, plot.height), gr - 1);
            const sr_next = @min(((@as(usize, py) + 1) * gr) / @as(usize, plot.height), gr - 1);
            var px: u16 = 0;
            while (px < plot.width) : (px += 1) {
                const sc = @min((@as(usize, px) * gc) / @as(usize, plot.width), gc - 1);
                const sc_next = @min(((@as(usize, px) + 1) * gc) / @as(usize, plot.width), gc - 1);
                const v = self.sampleAt(sr, sc);
                const norm = std.math.clamp((v - lo) / span, 0, 1);
                const band_idx: usize = @min(@as(usize, @intFromFloat(@floor(norm * @as(f64, @floatFromInt(lvls))))), lvls - 1);

                const v_r = self.sampleAt(sr, sc_next);
                const v_d = self.sampleAt(sr_next, sc);
                const b_r: usize = @min(@as(usize, @intFromFloat(@floor(std.math.clamp((v_r - lo) / span, 0, 1) * @as(f64, @floatFromInt(lvls))))), lvls - 1);
                const b_d: usize = @min(@as(usize, @intFromFloat(@floor(std.math.clamp((v_d - lo) / span, 0, 1) * @as(f64, @floatFromInt(lvls))))), lvls - 1);

                const is_cur = self.focused and (plot.x + px == cur_px) and (plot.y + py == cur_py);
                const shade_idx: usize = (band_idx * (bands.len - 1)) / @max(lvls - 1, 1);
                const edge = self.show_isolines and (b_r != band_idx or b_d != band_idx);
                const glyph: []const u8 = if (is_cur)
                    "╋"
                else if (edge and b_r != band_idx and b_d != band_idx)
                    "┼"
                else if (edge and b_r != band_idx)
                    "│"
                else if (edge and b_d != band_idx)
                    "─"
                else
                    bands[shade_idx];

                const st = if (is_cur)
                    self.selected_style.over(self.style)
                else if (norm >= 0.80)
                    self.peak_danger_style.over(self.style)
                else if (norm >= 0.55)
                    self.high_warning_style.over(self.style)
                else if (norm >= 0.25)
                    self.mid_accent_style.over(self.style)
                else
                    self.low_info_style.over(self.style);

                _ = buf.setCell(plot.x + px, plot.y + py, glyph, st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "contour plot renders elevation bands, isolines and cursor" {
    var cp: ContourPlot = .{
        .title = "Oven Heat",
        .cols = 6,
        .levels = 4,
        .cursor_col = 3,
        .cursor_row = 1,
        .values = &.{
            180, 190, 210, 220, 200, 185,
            190, 220, 250, 260, 230, 195,
            185, 205, 235, 240, 215, 190,
            175, 185, 200, 205, 190, 180,
        },
    };
    try testing.expect(cp.handleKey(.{ .code = .left }));
    try testing.expectEqual(@as(usize, 2), cp.cursor_col);
    try testing.expect(cp.handleMouse(.{ .col = 0, .row = 1, .button = .left, .action = .press }, .init(0, 0, 18, 5)));
    try testing.expectEqual(@as(usize, 0), cp.cursor_col);
    try testing.expectEqual(@as(usize, 0), cp.cursor_row);
    try expectRender(
        testing.allocator,
        24,
        5,
        cp,
        \\Oven Heat    (0,0) z=180
        \\╋···───┼───┼───┼───┼····
        \\···│───┼────███│───┼····
        \\···│───┼───┼───┼───┼····
        \\·······│░░░░░░░│········
        ,
    );
    try expectRender(testing.allocator, 0, 0, cp, "");
    try expectRender(testing.allocator, 1, 1, ContourPlot{}, "N");
}
