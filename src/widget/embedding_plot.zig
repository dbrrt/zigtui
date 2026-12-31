//! `EmbeddingPlot`: two-dimensional vector-embedding cluster scatter paired
//! with a pinned query marker (`✕`) and ranked nearest-neighbor sidebar.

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

pub const EmbeddingPoint = struct {
    label: []const u8,
    x: f64,
    y: f64,
    cluster: u8 = 0,
};

pub const EmbeddingPlot = struct {
    title: []const u8 = "Embedding Plot",
    query_label: []const u8 = "Query",
    query_x: f64 = 0,
    query_y: f64 = 0,
    points: []const EmbeddingPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No embeddings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    axis_style: Style = Style.default.withDim(),
    query_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    cluster_a_info_style: Style = Style.default.withFg(.cyan),
    cluster_b_success_style: Style = Style.default.withFg(.green),
    cluster_c_warning_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const cluster_glyphs = [_][]const u8{ "●", "▲", "■", "+" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    pub fn distanceToQuery(self: EmbeddingPlot, pt: EmbeddingPoint) f64 {
        return std.math.hypot(clean(pt.x) - clean(self.query_x), clean(pt.y) - clean(self.query_y));
    }

    fn clusterStyle(self: EmbeddingPlot, c: u8) Style {
        return switch (c % 3) {
            0 => self.cluster_a_info_style.over(self.style),
            1 => self.cluster_b_success_style.over(self.style),
            else => self.cluster_c_warning_style.over(self.style),
        };
    }

    pub fn nearestOrder(self: EmbeddingPlot, out: []usize) usize {
        const k: usize = @min(self.points.len, out.len);
        var i: usize = 0;
        while (i < k) : (i += 1) out[i] = i;
        var a: usize = 0;
        while (a < k) : (a += 1) {
            var best = a;
            var best_d = self.distanceToQuery(self.points[out[a]]);
            var b: usize = a + 1;
            while (b < k) : (b += 1) {
                const d = self.distanceToQuery(self.points[out[b]]);
                if (d < best_d) {
                    best = b;
                    best_d = d;
                }
            }
            if (best != a) std.mem.swap(usize, &out[a], &out[best]);
        }
        return k;
    }

    pub fn handleKey(self: *EmbeddingPlot, key: Key) bool {
        const n = self.points.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EmbeddingPlot, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const side_w: u16 = if (body.width >= 30) @min(@as(u16, 18), body.width / 2) else 0;
            const plot_w: u16 = body.width -| side_w;
            if (side_w > 0 and event.col >= body.x + plot_w) {
                var order: [64]usize = undefined;
                const k = self.nearestOrder(&order);
                const r_idx: usize = event.row - body.y;
                if (r_idx < k) {
                    self.selected = order[r_idx];
                    return true;
                }
            } else if (plot_w > 0) {
                self.selected = @min((@as(usize, event.col - body.x) * n) / @as(usize, plot_w), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: EmbeddingPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.points.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const sp = self.points[sel];
        const dist = self.distanceToQuery(sp);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var dbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} d={s} [c{d}]",
                .{ sp.label, format.compact(dist, &dbuf), sp.cluster },
                self.clusterStyle(sp.cluster),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const side_w: u16 = if (body.width >= 30) @min(@as(u16, 19), body.width / 2) else 0;
        const plot_w: u16 = if (side_w > 0) body.width - side_w - 1 else body.width;
        const plot_rect: Rect = .init(body.x, body.y, plot_w, body.height);

        // Bounds across query + all points.
        var x_lo = clean(self.query_x);
        var x_hi = x_lo;
        var y_lo = clean(self.query_y);
        var y_hi = y_lo;
        for (self.points) |pt| {
            const px = clean(pt.x);
            const py = clean(pt.y);
            x_lo = @min(x_lo, px);
            x_hi = @max(x_hi, px);
            y_lo = @min(y_lo, py);
            y_hi = @max(y_hi, py);
        }
        const x_pad = @max(0.2, (x_hi - x_lo) * 0.12);
        const y_pad = @max(0.2, (y_hi - y_lo) * 0.12);
        x_lo -= x_pad;
        x_hi += x_pad;
        y_lo -= y_pad;
        y_hi += y_pad;
        const x_span = @max(1e-6, x_hi - x_lo);
        const y_span = @max(1e-6, y_hi - y_lo);

        if (!plot_rect.isEmpty()) {
            const ax_st = self.axis_style.over(self.style);
            const mid_x = plot_rect.x + plot_rect.width / 2;
            const mid_y = plot_rect.y + plot_rect.height / 2;
            var cx: u16 = 0;
            while (cx < plot_rect.width) : (cx += 1) {
                _ = buf.setCell(plot_rect.x + cx, mid_y, "─", ax_st);
            }
            var cy: u16 = 0;
            while (cy < plot_rect.height) : (cy += 1) {
                _ = buf.setCell(mid_x, plot_rect.y + cy, "│", ax_st);
            }
            _ = buf.setCell(mid_x, mid_y, "┼", ax_st);

            const pw_f: f64 = @floatFromInt(plot_rect.width - 1);
            const ph_f: f64 = @floatFromInt(plot_rect.height - 1);

            for (self.points, 0..) |pt, idx| {
                if (idx == sel) continue;
                const nx = std.math.clamp((clean(pt.x) - x_lo) / x_span, 0, 1);
                const ny = std.math.clamp((clean(pt.y) - y_lo) / y_span, 0, 1);
                const gx = plot_rect.x + @as(u16, @intFromFloat(@round(nx * pw_f)));
                const gy = plot_rect.y + (plot_rect.height - 1) - @as(u16, @intFromFloat(@round(ny * ph_f)));
                _ = buf.setCell(gx, gy, cluster_glyphs[pt.cluster % cluster_glyphs.len], self.clusterStyle(pt.cluster));
            }

            // Query pin `✕`.
            const qnx = std.math.clamp((clean(self.query_x) - x_lo) / x_span, 0, 1);
            const qny = std.math.clamp((clean(self.query_y) - y_lo) / y_span, 0, 1);
            const qgx = plot_rect.x + @as(u16, @intFromFloat(@round(qnx * pw_f)));
            const qgy = plot_rect.y + (plot_rect.height - 1) - @as(u16, @intFromFloat(@round(qny * ph_f)));
            _ = buf.setCell(qgx, qgy, "✕", self.query_accent_style.over(self.style));

            // Selected embedding point on top (`◆` when focused).
            const snx = std.math.clamp((clean(sp.x) - x_lo) / x_span, 0, 1);
            const sny = std.math.clamp((clean(sp.y) - y_lo) / y_span, 0, 1);
            const sgx = plot_rect.x + @as(u16, @intFromFloat(@round(snx * pw_f)));
            const sgy = plot_rect.y + (plot_rect.height - 1) - @as(u16, @intFromFloat(@round(sny * ph_f)));
            _ = buf.setCell(
                sgx,
                sgy,
                if (self.focused) "◆" else cluster_glyphs[sp.cluster % cluster_glyphs.len],
                if (self.focused) self.selected_style.over(self.style) else self.clusterStyle(sp.cluster),
            );
        }

        if (side_w > 0) {
            const sep_x = body.x + plot_w;
            const brd_st = self.border_style.over(self.style);
            var sy: u16 = 0;
            while (sy < body.height) : (sy += 1) {
                _ = buf.setCell(sep_x, body.y + sy, "│", brd_st);
            }

            var order: [64]usize = undefined;
            const k = self.nearestOrder(&order);
            const sx = sep_x + 1;
            var r: u16 = 0;
            while (r < body.height and r < k) : (r += 1) {
                const idx = order[r];
                const pt = self.points[idx];
                const is_sel = (idx == sel) and self.focused;
                const d = self.distanceToQuery(pt);
                var dbuf: [12]u8 = undefined;
                var lbuf: [40]u8 = undefined;
                const mark: []const u8 = if (is_sel) "◆" else cluster_glyphs[pt.cluster % cluster_glyphs.len];
                const txt = std.fmt.bufPrint(
                    &lbuf,
                    "{s}{d}.{s} {s}",
                    .{ mark, r + 1, pt.label, format.compact(d, &dbuf) },
                ) catch pt.label;
                rows.cut(
                    .init(sx, body.y + r, side_w, 1),
                    txt,
                    if (is_sel) self.selected_style.over(self.style) else self.clusterStyle(pt.cluster),
                    buf,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "embedding plot ranks nearest neighbors to query pin and renders scatter" {
    var ep: EmbeddingPlot = .{
        .title = "Recipe Embeddings",
        .query_label = "Creamy Rice",
        .query_x = 0.75,
        .query_y = 0.65,
        .points = &.{
            .{ .label = "Risotto", .x = 0.82, .y = 0.70, .cluster = 0 },
            .{ .label = "Paella", .x = 0.60, .y = 0.48, .cluster = 0 },
            .{ .label = "Ramen", .x = -0.55, .y = 0.35, .cluster = 1 },
            .{ .label = "Sorbet", .x = -0.40, .y = -0.72, .cluster = 2 },
        },
    };
    var order: [8]usize = undefined;
    const k = ep.nearestOrder(&order);
    try testing.expectEqual(@as(usize, 4), k);
    try testing.expectEqual(@as(usize, 0), order[0]);
    try testing.expect(ep.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ep.selected);
    try testing.expect(ep.handleMouse(.{ .col = 38, .row = 1, .button = .left, .action = .press }, .init(0, 0, 48, 7)));
    try testing.expectEqual(@as(usize, 0), ep.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 7));
    defer buf.deinit();
    ep.render(.init(0, 0, 48, 7), &buf);
    try expectRender(testing.allocator, 0, 0, ep, "");
    try expectRender(testing.allocator, 1, 1, EmbeddingPlot{}, "N");
}
