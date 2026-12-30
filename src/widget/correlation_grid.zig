//! `CorrelationGrid`: lower-triangular asset correlation matrix (`-1.0..+1.0`)
//! colored and shaded from inverse (`-1.0`) through uncorrelated (`0`) to lockstep (`+1.0`).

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

pub const CorrelationGrid = struct {
    title: []const u8 = "Correlation",
    assets: []const []const u8 = &.{},
    /// Square or lower-triangular correlation rows (`[-1.0, +1.0]`).
    matrix: []const []const f64 = &.{},
    lower_triangle_only: bool = true,
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No matrix",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_pos_danger_style: Style = Style.default.withFg(.red).withBold(),
    mod_pos_warning_style: Style = Style.default.withFg(.yellow),
    neutral_muted_style: Style = Style.default.withDim(),
    neg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanCorr(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1.0, 1.0) else 0;
    }

    pub fn dim(self: CorrelationGrid) usize {
        return @max(self.assets.len, self.matrix.len);
    }

    pub fn corrAt(self: CorrelationGrid, r: usize, c: usize) f64 {
        if (r == c) return 1.0;
        if (r < self.matrix.len and c < self.matrix[r].len) return cleanCorr(self.matrix[r][c]);
        if (c < self.matrix.len and r < self.matrix[c].len) return cleanCorr(self.matrix[c][r]);
        return 0;
    }

    fn cellStyle(self: CorrelationGrid, v: f64) Style {
        if (v >= 0.65) return self.high_pos_danger_style.over(self.style);
        if (v >= 0.25) return self.mod_pos_warning_style.over(self.style);
        if (v <= -0.25) return self.neg_info_style.over(self.style);
        return self.neutral_muted_style.over(self.style);
    }

    pub fn handleKey(self: *CorrelationGrid, key: Key) bool {
        const n = self.dim();
        if (!self.focused or n == 0) return false;
        var r = @min(self.selected_row, n - 1);
        var c = @min(self.selected_col, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            r -|= 1;
            if (self.lower_triangle_only and c > r) c = r;
            self.selected_row = r;
            self.selected_col = c;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            r = @min(r + 1, n - 1);
            self.selected_row = r;
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            c -|= 1;
            self.selected_col = c;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            const max_c = if (self.lower_triangle_only) r else n - 1;
            c = @min(c + 1, max_c);
            self.selected_col = c;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CorrelationGrid, event: MouseEvent, area: Rect) bool {
        const n = self.dim();
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const has_hdr = self.show_header and area.height > 1;
        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty() or !body.contains(event.position())) return false;
        const has_col_hdr = body.height >= 3;
        const grid = rows.below(body, @intFromBool(has_col_hdr));
        if (grid.isEmpty() or !grid.contains(event.position())) return false;
        const lbl_w: u16 = @min(@as(u16, 6), grid.width / 3);
        if (event.col < grid.x + lbl_w) return false;
        const cell_w: usize = @max(@as(usize, 4), (@as(usize, grid.width - lbl_w)) / n);
        const r = @min(@as(usize, event.row - grid.y), n - 1);
        var c = @min(@as(usize, event.col - grid.x - lbl_w) / cell_w, n - 1);
        if (self.lower_triangle_only and c > r) c = r;
        self.selected_row = r;
        self.selected_col = c;
        return true;
    }

    pub fn render(self: CorrelationGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.dim();
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sr = @min(self.selected_row, n - 1);
        const sc = @min(self.selected_col, if (self.lower_triangle_only) sr else n - 1);
        const sv = self.corrAt(sr, sc);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            const rn = if (sr < self.assets.len) self.assets[sr] else "R";
            const cn = if (sc < self.assets.len) self.assets[sc] else "C";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}/{s}: {s}{s}",
                .{
                    rn,
                    cn,
                    if (sv >= 0) "+" else "",
                    format.compact(sv, &vbuf),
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
        const cell_w: u16 = @intCast(@max(@as(usize, 4), @as(usize, grid_w) / n));
        const lbl_st = self.label_style.over(self.style);

        if (has_col_hdr) {
            for (0..n) |ci| {
                const cx_usz = @as(usize, lbl_w) + ci * @as(usize, cell_w);
                if (cx_usz >= body.width) break;
                const cname = if (ci < self.assets.len) self.assets[ci] else "";
                const avail = @min(cell_w, body.width - @as(u16, @intCast(cx_usz)));
                rows.cut(.init(body.x + @as(u16, @intCast(cx_usz)), body.y, avail, 1), cname, lbl_st, buf);
            }
        }

        const grid = rows.below(body, @intFromBool(has_col_hdr));
        if (grid.isEmpty()) return;

        const vis_r: usize = grid.height;
        const top_r: usize = if (sr >= vis_r) sr - vis_r + 1 else 0;

        var ry: u16 = 0;
        while (ry < grid.height and top_r + ry < n) : (ry += 1) {
            const ri = top_r + ry;
            const row_y = grid.y + ry;
            const rname = if (ri < self.assets.len) self.assets[ri] else "";
            rows.cut(.init(grid.x, row_y, lbl_w, 1), rname, lbl_st, buf);

            for (0..n) |ci| {
                if (self.lower_triangle_only and ci > ri) break;
                const cx_usz = @as(usize, lbl_w) + ci * @as(usize, cell_w);
                if (cx_usz >= grid.width) break;
                const cx = grid.x + @as(u16, @intCast(cx_usz));
                const avail = @min(cell_w, grid.x + grid.width - cx);

                const val = self.corrAt(ri, ci);
                const is_sel = (ri == sr and ci == sc) and self.focused;
                const st = if (is_sel) self.selected_style.over(self.style) else self.cellStyle(val);

                var cbuf: [16]u8 = undefined;
                var nbuf: [16]u8 = undefined;
                const num = format.compact(val, &nbuf);
                const txt = if (is_sel)
                    std.fmt.bufPrint(&cbuf, "◆{s}", .{num}) catch "◆"
                else
                    std.fmt.bufPrint(&cbuf, "{s}{s}", .{ if (val >= 0) "+" else "", num }) catch num;
                rows.cut(.init(cx, row_y, avail, 1), txt, st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "correlation grid renders lower-triangular asset correlations" {
    var cg: CorrelationGrid = .{
        .title = "Pantry Basket Corr",
        .assets = &.{ "WHT", "CRN", "SOY", "SUG" },
        .matrix = &.{
            &.{1.00},
            &.{ 0.78, 1.00 },
            &.{ 0.62, 0.71, 1.00 },
            &.{ -0.34, -0.22, -0.15, 1.00 },
        },
        .selected_row = 2,
        .selected_col = 0,
    };
    try testing.expectApproxEqAbs(@as(f64, 0.62), cg.corrAt(0, 2), 1e-6);
    try testing.expect(cg.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cg.selected_col);
    try testing.expect(cg.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 7));
    defer buf.deinit();
    cg.render(.init(0, 0, 36, 7), &buf);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, CorrelationGrid{}, "N");
}
