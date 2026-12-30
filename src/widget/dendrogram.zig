//! `Dendrogram`: hierarchical agglomerative clustering merge tree scaled by
//! linkage distance with an interactive cut-threshold line and cluster count.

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

pub const DendroMerge = struct {
    /// `0 .. leaves.len - 1` references a leaf; `leaves.len + i` references `merges[i]`.
    left: usize,
    right: usize,
    distance: f64,
};

pub const Dendrogram = struct {
    title: []const u8 = "Dendrogram",
    leaves: []const []const u8 = &.{},
    merges: []const DendroMerge = &.{},
    cut_distance: ?f64 = null,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No clusters",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    branch_accent_style: Style = Style.default.withFg(.cyan),
    cluster_success_style: Style = Style.default.withFg(.green).withBold(),
    cut_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_leaves: usize = 24;
    const max_nodes: usize = 48;

    fn cleanDist(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    pub fn clusterCount(self: Dendrogram) usize {
        const l_cnt = self.leaves.len;
        if (l_cnt == 0) return 0;
        const cut = if (self.cut_distance) |cd| cleanDist(cd) else return 1;
        var merged_below: usize = 0;
        for (self.merges) |m| {
            if (cleanDist(m.distance) <= cut) merged_below += 1;
        }
        return if (merged_below >= l_cnt) 1 else l_cnt - merged_below;
    }

    pub fn handleKey(self: *Dendrogram, key: Key) bool {
        if (!self.focused or self.leaves.len == 0) return false;
        if (self.merges.len > 0) {
            const cur = @min(self.selected, self.merges.len - 1);
            if (key.is(.up) or key.matches('k', .{})) {
                self.selected = cur -| 1;
                return true;
            }
            if (key.is(.down) or key.matches('j', .{})) {
                self.selected = @min(cur + 1, self.merges.len - 1);
                return true;
            }
        }
        if (self.cut_distance) |cd| {
            var max_d: f64 = 1.0;
            for (self.merges) |m| max_d = @max(max_d, cleanDist(m.distance));
            const step = max_d * 0.1;
            if (key.is(.left) or key.matches('h', .{})) {
                self.cut_distance = @max(0, cleanDist(cd) - step);
                return true;
            }
            if (key.is(.right) or key.matches('l', .{})) {
                self.cut_distance = @min(max_d, cleanDist(cd) + step);
                return true;
            }
        }
        return false;
    }

    pub fn handleMouse(self: *Dendrogram, event: MouseEvent, area: Rect) bool {
        if (self.leaves.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        var max_d: f64 = 1.0;
        for (self.merges) |m| max_d = @max(max_d, cleanDist(m.distance));
        const has_hdr = self.show_header and area.height > 1;
        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return false;
        const label_w: u16 = if (body.width >= 16) @min(10, body.width / 3) else 0;
        if (event.col >= body.x + label_w and body.width > label_w + 1) {
            const rel: f64 = @floatFromInt(event.col - (body.x + label_w));
            const denom: f64 = @floatFromInt(body.width - label_w - 1);
            self.cut_distance = std.math.clamp(rel / denom, 0, 1) * max_d;
            return true;
        }
        if (self.merges.len > 0 and event.row >= body.y) {
            const rel_r: usize = event.row - body.y;
            self.selected = @min((rel_r * self.merges.len) / @as(usize, @max(body.height, 1)), self.merges.len - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: Dendrogram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const l_cnt = @min(self.leaves.len, max_leaves);
        if (l_cnt == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }
        const m_cnt = @min(self.merges.len, max_nodes - l_cnt);

        var max_d: f64 = 1e-6;
        for (self.merges[0..m_cnt]) |m| {
            max_d = @max(max_d, cleanDist(m.distance));
        }

        const sel_m = if (m_cnt > 0) @min(self.selected, m_cnt - 1) else 0;
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var dbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            if (self.cut_distance) |cd| {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "cut={s} k={d}",
                    .{ format.compact(cleanDist(cd), &dbuf), self.clusterCount() },
                    meta,
                    buf,
                );
            } else if (m_cnt > 0) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "d={s}",
                    .{format.compact(cleanDist(self.merges[sel_m].distance), &dbuf)},
                    meta,
                    buf,
                );
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const label_w: u16 = if (body.width >= 16) @min(10, body.width / 3) else 0;
        const tree_w = body.width - label_w;
        if (tree_w == 0) return;
        const tx = body.x + label_w;
        const w_max: f64 = @floatFromInt(tree_w - 1);

        var node_row: [max_nodes]u16 = .{0} ** max_nodes;
        var node_col: [max_nodes]u16 = .{0} ** max_nodes;
        var valid: [max_nodes]bool = .{false} ** max_nodes;

        const h_max: f64 = @floatFromInt(body.height - 1);
        for (0..l_cnt) |li| {
            const ry: u16 = if (l_cnt == 1)
                0
            else
                @intFromFloat(@round((@as(f64, @floatFromInt(li)) / @as(f64, @floatFromInt(l_cnt - 1))) * h_max));
            node_row[li] = ry;
            node_col[li] = 0;
            valid[li] = true;
            if (label_w > 0) {
                rows.cut(.init(body.x, body.y + ry, label_w -| 1, 1), self.leaves[li], meta, buf);
            }
        }

        const cut_val: ?f64 = if (self.cut_distance) |cd| cleanDist(cd) else null;
        if (cut_val) |cv| {
            const cc: u16 = @intFromFloat(@round(std.math.clamp(cv / max_d, 0, 1) * w_max));
            var ry: u16 = 0;
            while (ry < body.height) : (ry += 1) {
                _ = buf.setCell(tx + cc, body.y + ry, "┊", self.cut_warning_style.over(self.style));
            }
        }

        for (0..m_cnt) |mi| {
            const m = self.merges[mi];
            const nid = l_cnt + mi;
            if (m.left >= nid or m.right >= nid or !valid[m.left] or !valid[m.right]) continue;

            const d = cleanDist(m.distance);
            var mc: u16 = @intFromFloat(@round(std.math.clamp(d / max_d, 0, 1) * w_max));
            mc = @max(mc, @min(@as(u16, @intCast(tree_w - 1)), @max(node_col[m.left], node_col[m.right]) +| 1));

            const r_a = node_row[m.left];
            const r_b = node_row[m.right];
            const r_top = @min(r_a, r_b);
            const r_bot = @max(r_a, r_b);
            const r_mid = (r_top + r_bot) / 2;

            node_row[nid] = r_mid;
            node_col[nid] = mc;
            valid[nid] = true;

            const below_cut = if (cut_val) |cv| d <= cv else false;
            const is_sel = self.focused and mi == sel_m;
            const bst = if (is_sel)
                self.selected_style.over(self.style)
            else if (below_cut)
                self.cluster_success_style.over(self.style)
            else
                self.branch_accent_style.over(self.style);

            // Horizontal arms from left & right children out to merge column `mc`.
            var cx = node_col[m.left];
            while (cx < mc) : (cx += 1) {
                _ = buf.setCell(tx + cx, body.y + r_a, "─", bst);
            }
            cx = node_col[m.right];
            while (cx < mc) : (cx += 1) {
                _ = buf.setCell(tx + cx, body.y + r_b, "─", bst);
            }

            // Vertical spine connecting r_top..r_bot at `mc`.
            if (r_top == r_bot) {
                _ = buf.setCell(tx + mc, body.y + r_top, "┼", bst);
            } else {
                var ry = r_top;
                while (ry <= r_bot) : (ry += 1) {
                    const g = if (ry == r_top) "┐" else if (ry == r_bot) "┘" else if (ry == r_mid) "├" else "│";
                    _ = buf.setCell(tx + mc, body.y + ry, g, bst);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dendrogram renders hierarchical linkage branches and cut threshold" {
    var dg: Dendrogram = .{
        .title = "Broth Clusters",
        .cut_distance = 0.55,
        .leaves = &.{ "Shoyu", "Shio", "Tonkotsu", "Miso" },
        .merges = &.{
            .{ .left = 0, .right = 1, .distance = 0.25 },
            .{ .left = 2, .right = 3, .distance = 0.45 },
            .{ .left = 4, .right = 5, .distance = 0.90 },
        },
    };
    try testing.expectEqual(@as(usize, 2), dg.clusterCount());
    try testing.expect(dg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dg.selected);
    try testing.expect(dg.handleKey(.{ .code = .right }));
    try testing.expect(dg.handleMouse(.{ .col = 18, .row = 2, .button = .left, .action = .press }, .init(0, 0, 36, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 6));
    defer buf.deinit();
    dg.render(.init(0, 0, 36, 6), &buf);
    try expectRender(testing.allocator, 0, 0, dg, "");
    try expectRender(testing.allocator, 1, 1, Dendrogram{}, "N");
}
