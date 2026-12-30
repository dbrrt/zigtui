//! `AdjacencyMatrix`: seriated node-by-node directed connectivity grid shaded
//! by edge weight with 2D keyboard and mouse cursor inspection.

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

pub const AdjacencyMatrix = struct {
    title: []const u8 = "Adjacency",
    nodes: []const []const u8 = &.{},
    /// Row-major `N × N` edge weights (`weights[src * nodes.len + dst]`).
    weights: []const f64 = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    peak_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const shades = [_][]const u8{ "·", "░", "▒", "▓", "█" };

    fn cleanWeight(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e12) else 0;
    }

    pub fn weightAt(self: AdjacencyMatrix, r: usize, c: usize) f64 {
        const n = self.nodes.len;
        if (r >= n or c >= n) return 0;
        const idx = r *| n +| c;
        if (idx >= self.weights.len) return 0;
        return cleanWeight(self.weights[idx]);
    }

    pub fn handleKey(self: *AdjacencyMatrix, key: Key) bool {
        const n = self.nodes.len;
        if (!self.focused or n == 0) return false;
        const cr = @min(self.selected_row, n - 1);
        const cc = @min(self.selected_col, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = cc -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(cc + 1, n - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cr -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cr + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AdjacencyMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const has_hdr = self.show_header and area.height > 1;
        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.height > 2) body = rows.below(body, 1);
        if (body.isEmpty() or !body.contains(event.position())) return false;

        const label_w: u16 = if (body.width >= 14) @min(8, body.width / 3) else 0;
        if (event.col < body.x + label_w) return false;
        const grid_w = body.width - label_w;
        if (grid_w == 0) return false;
        const cell_w: usize = @max(1, @as(usize, grid_w) / n);
        self.selected_col = @min((@as(usize, event.col - body.x - label_w)) / cell_w, n - 1);
        self.selected_row = @min(@as(usize, event.row - body.y), n - 1);
        return true;
    }

    pub fn render(self: AdjacencyMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_w: f64 = 0;
        for (0..@min(n, 64)) |r| {
            for (0..@min(n, 64)) |c| {
                max_w = @max(max_w, self.weightAt(r, c));
            }
        }
        if (!(max_w > 0)) max_w = 1.0;

        const sr = @min(self.selected_row, n - 1);
        const sc = @min(self.selected_col, n - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var wbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}->{s} {s}",
                .{ self.nodes[sr], self.nodes[sc], format.compact(self.weightAt(sr, sc), &wbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const label_w: u16 = if (body.width >= 14) @min(8, body.width / 3) else 0;
        const grid_w = body.width - label_w;
        if (grid_w == 0) return;
        const cell_w: u16 = @max(@as(u16, 1), @min(@as(u16, 4), grid_w / @as(u16, @intCast(n))));
        const gx = body.x + label_w;

        if (body.height > 2) {
            const col_hdr_y = body.y;
            for (0..n) |ci| {
                const cx = gx + @as(u16, @intCast(ci)) *| cell_w;
                if (cx >= body.x + body.width) break;
                const avail = @min(cell_w, (body.x + body.width) - cx);
                const cst = if (self.focused and ci == sc) self.header_style.over(self.style) else meta;
                rows.cut(.init(cx, col_hdr_y, avail, 1), self.nodes[ci], cst, buf);
            }
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const vis_rows = @min(n, body.height);
        const start_r = if (sr >= vis_rows) sr - vis_rows + 1 else 0;

        for (0..vis_rows) |vi| {
            const ri = start_r + vi;
            const ry = body.y + @as(u16, @intCast(vi));
            if (label_w > 0) {
                const rst = if (self.focused and ri == sr) self.header_style.over(self.style) else meta;
                rows.cut(.init(body.x, ry, label_w -| 1, 1), self.nodes[ri], rst, buf);
            }
            for (0..n) |ci| {
                const cx = gx + @as(u16, @intCast(ci)) *| cell_w;
                if (cx >= body.x + body.width) break;
                const avail = @min(cell_w, (body.x + body.width) - cx);
                const w = self.weightAt(ri, ci);
                const ratio = std.math.clamp(w / max_w, 0, 1);
                const is_sel = self.focused and ri == sr and ci == sc;

                const level: usize = if (w <= 0) 0 else @as(usize, 1) + @min(@as(usize, @intFromFloat(@floor(ratio * 3.999))), @as(usize, 3));
                const glyph = if (ri == ci and w <= 0) "╲" else shades[level];
                const cell_st = if (is_sel)
                    self.selected_style.over(self.style)
                else switch (level) {
                    0 => self.axis_style.over(self.style),
                    1 => self.low_info_style.over(self.style),
                    2 => self.mid_accent_style.over(self.style),
                    3 => self.high_warning_style.over(self.style),
                    else => self.peak_danger_style.over(self.style),
                };

                const fill_w = if (avail > 1) avail - 1 else 1;
                var dx: u16 = 0;
                while (dx < fill_w) : (dx += 1) {
                    _ = buf.setCell(cx + dx, ry, glyph, cell_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "adjacency matrix shades directed connectivity weights and moves 2D cursor" {
    var am: AdjacencyMatrix = .{
        .title = "Pairings",
        .nodes = &.{ "Soy", "Miso", "Dashi", "Yuzu" },
        .weights = &.{
            0,  14, 22, 6,
            12, 0,  28, 4,
            20, 26, 0,  11,
            8,  5,  15, 0,
        },
    };
    try testing.expect(am.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), am.selected_col);
    try testing.expect(am.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), am.selected_row);
    try testing.expect(am.handleMouse(.{ .col = 10, .row = 2, .button = .left, .action = .press }, .init(0, 0, 28, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 28, 6));
    defer buf.deinit();
    am.render(.init(0, 0, 28, 6), &buf);
    try expectRender(testing.allocator, 0, 0, am, "");
    try expectRender(testing.allocator, 1, 1, AdjacencyMatrix{}, "N");
}
