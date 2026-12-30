//! `VectorField`: 2D vector grid rendered with eight-way directional arrows,
//! magnitude color tiers, and a 2D cursor readout.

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

pub const VectorField = struct {
    title: []const u8 = "Vectors",
    /// Row-major `(dx, dy)` samples (`row * cols + col`); `+y` points up.
    vectors: []const [2]f64 = &.{},
    cols: usize = 0,
    cursor_col: usize = 0,
    cursor_row: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No vectors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    calm_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    strong_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const arrows = [_][]const u8{ "→", "↗", "↑", "↖", "←", "↙", "↓", "↘" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn gridCols(self: VectorField) usize {
        if (self.vectors.len == 0 or self.cols == 0) return 0;
        return @min(self.cols, self.vectors.len);
    }

    pub fn gridRows(self: VectorField) usize {
        const c = self.gridCols();
        if (c == 0) return 0;
        return self.vectors.len / c;
    }

    fn vecAt(self: VectorField, r: usize, c: usize) [2]f64 {
        const cols = self.gridCols();
        const idx = r *| cols +| c;
        if (idx >= self.vectors.len) return .{ 0, 0 };
        return .{ clean(self.vectors[idx][0]), clean(self.vectors[idx][1]) };
    }

    fn arrowFor(dx: f64, dy: f64) []const u8 {
        const mag = std.math.hypot(dx, dy);
        if (mag < 1e-6) return "·";
        var ang = std.math.atan2(dy, dx);
        if (ang < 0) ang += std.math.tau;
        const sector: usize = @as(usize, @intFromFloat(@floor((ang + std.math.pi / 8.0) / (std.math.pi / 4.0)))) % 8;
        return arrows[sector];
    }

    pub fn handleKey(self: *VectorField, key: Key) bool {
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

    pub fn handleMouse(self: *VectorField, event: MouseEvent, area: Rect) bool {
        const gc = self.gridCols();
        const gr = self.gridRows();
        if (gc == 0 or gr == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const hdr: u16 = @intFromBool(self.show_header and area.height > 1);
        const plot = rows.below(area, hdr);
        if (plot.isEmpty() or !plot.contains(event.position())) return false;
        if (event.isLeft(.press) or event.action == .drag) {
            self.cursor_col = @min((@as(usize, event.col - plot.x) * gc) / @as(usize, plot.width), gc - 1);
            self.cursor_row = @min((@as(usize, event.row - plot.y) * gr) / @as(usize, plot.height), gr - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: VectorField, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const gc = self.gridCols();
        const gr = self.gridRows();
        if (gc == 0 or gr == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_mag: f64 = 0;
        for (0..gr) |r| {
            for (0..gc) |c| {
                const v = self.vecAt(r, c);
                max_mag = @max(max_mag, std.math.hypot(v[0], v[1]));
            }
        }
        if (max_mag < 1e-9) max_mag = 1.0;

        const cc = @min(self.cursor_col, gc - 1);
        const cr = @min(self.cursor_row, gr - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const cv = self.vecAt(cr, cc);
            const cmag = std.math.hypot(cv[0], cv[1]);
            var mbuf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "({d},{d}) |v|={s}",
                .{ cc, cr, format.compact(cmag, &mbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;
        const cell_w: usize = @max(1, @as(usize, plot.width) / gc);
        const cols_shown = @min(gc, @as(usize, plot.width));
        const rows_shown = @min(gr, @as(usize, plot.height));

        for (0..rows_shown) |ri| {
            const sr = (ri * gr) / rows_shown;
            const py: u16 = plot.y + @as(u16, @intCast(ri));
            for (0..cols_shown) |ci| {
                const sc = (ci * gc) / cols_shown;
                const px_off = ci * cell_w;
                if (px_off >= plot.width) break;
                const px: u16 = plot.x + @as(u16, @intCast(px_off));
                const v = self.vecAt(sr, sc);
                const mag = std.math.hypot(v[0], v[1]);
                const ratio = std.math.clamp(mag / max_mag, 0, 1);
                const is_cur = self.focused and sr == cr and sc == cc;
                const st = if (is_cur)
                    self.selected_style.over(self.style)
                else if (ratio >= 0.66)
                    self.strong_warning_style.over(self.style)
                else if (ratio >= 0.25)
                    self.mid_accent_style.over(self.style)
                else
                    self.calm_info_style.over(self.style);
                _ = buf.setCell(px, py, arrowFor(v[0], v[1]), st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "vector field renders directional arrows and cursor magnitude" {
    var vf: VectorField = .{
        .title = "Airflow",
        .cols = 4,
        .cursor_col = 1,
        .cursor_row = 0,
        .vectors = &.{
            .{ 1, 0 },  .{ 1, 1 }, .{ 0, 2 }, .{ -1, 1 },
            .{ 0, -1 }, .{ 0, 0 }, .{ 0, 1 }, .{ -2, 0 },
            .{ 1, -1 }, .{ 2, 0 }, .{ 1, 1 }, .{ 0, -1 },
        },
    };
    try expectRender(
        testing.allocator,
        24,
        4,
        vf,
        \\Airflow    (1,0) |v|=1.4
        \\→     ↗     ↑     ↖
        \\↓     ·     ↑     ←
        \\↘     →     ↗     ↓
        ,
    );
    try testing.expect(vf.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 2), vf.cursor_col);
    try testing.expect(vf.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 24, 4)));
    try testing.expectEqual(@as(usize, 0), vf.cursor_col);
    try expectRender(testing.allocator, 0, 0, vf, "");
    try expectRender(testing.allocator, 1, 1, VectorField{}, "N");
}
