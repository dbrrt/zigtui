//! `HashRingView`: consistent-hashing token ring plotting virtual-node
//! ownership shares, hot-shard skew warnings, and active rebalancing moves.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const HashRingNodeRow = struct {
    node_name: []const u8,
    vnodes: u16 = 256,
    ownership_pct: u8 = 25,
    ops_per_sec: u32 = 12_000,
    moving_vnodes: i16 = 0,
    hot_skew: bool = false,
};

pub const HashRingView = struct {
    ring_title: []const u8 = "Consistent Hash Ring: order-cache",
    nodes: []const HashRingNodeRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_vnode_counts: bool = true,
    show_ring_bar: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes joined to consistent hash ring",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    moving_info_style: Style = Style.default.withFg(.cyan).withBold(),
    skew_danger_style: Style = Style.default.withFg(.red).withBold(),
    ring_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn skewedNodeCount(self: HashRingView) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.hot_skew) count += 1;
        }
        return count;
    }

    pub fn totalVnodes(self: HashRingView) u32 {
        var sum: u32 = 0;
        for (self.nodes) |nd| sum +|= nd.vnodes;
        return sum;
    }

    pub fn takeRebalance(self: *HashRingView) ?usize {
        const r = self.rebalance_requested;
        self.rebalance_requested = null;
        return r;
    }

    pub fn handleKey(self: *HashRingView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('v', .{})) {
            self.show_vnode_counts = !self.show_vnode_counts;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_ring_bar = !self.show_ring_bar;
            return true;
        }
        const n = self.nodes.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.rebalance_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HashRingView, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.rebalance_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: HashRingView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const bal_st = self.balanced_success_style.over(self.style);
        const mov_st = self.moving_info_style.over(self.style);
        const skw_st = self.skew_danger_style.over(self.style);
        const rng_st = self.ring_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const skews = self.skewedNodeCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} vn · {d} skew",
                .{ self.totalVnodes(), skews },
                if (skews > 0) skw_st else bal_st,
                buf,
            );
            rows.cut(hdr, self.ring_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const nd = self.nodes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = std.math.clamp(nd.ownership_pct, 0, 100);
            const row_st = if (nd.hot_skew)
                skw_st
            else if (nd.moving_vnodes != 0)
                mov_st
            else
                bal_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>2}%", .{pct}, row_st, buf);
            if (nd.moving_vnodes > 0) {
                rem = rows.rightFmt(rem, 6, " +{d}mv", .{nd.moving_vnodes}, mov_st, buf);
            } else if (nd.moving_vnodes < 0) {
                rem = rows.rightFmt(rem, 6, " {d}mv", .{nd.moving_vnodes}, mov_st, buf);
            }
            if (self.show_vnode_counts) {
                rem = rows.rightFmt(rem, 6, " {d}vn", .{nd.vnodes}, rng_st, buf);
            }
            if (self.show_ring_bar and rem.width >= 14) {
                const filled: usize = (@as(usize, pct) * 8 + 50) / 100;
                var bbuf: [32]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 8) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) row_st else trk_st, buf);
            }

            rem = rows.left(
                rem,
                if (nd.hot_skew) "[!HOT] " else if (nd.moving_vnodes != 0) "[~REB] " else "[●BAL] ",
                row_st,
                buf,
            );
            rows.cut(
                rem,
                nd.node_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hash ring view sums virtual nodes and flags hot skew" {
    var hr: HashRingView = .{
        .nodes = &.{
            .{ .node_name = "ring-node-a", .vnodes = 256, .ownership_pct = 48, .hot_skew = true, .moving_vnodes = -32 },
            .{ .node_name = "ring-node-b", .vnodes = 256, .ownership_pct = 26, .moving_vnodes = 16 },
            .{ .node_name = "ring-node-c", .vnodes = 256, .ownership_pct = 26, .moving_vnodes = 16 },
        },
    };
    try testing.expectEqual(@as(u32, 768), hr.totalVnodes());
    try testing.expectEqual(@as(usize, 1), hr.skewedNodeCount());
    try testing.expect(hr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hr.selected);
    try testing.expect(hr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), hr.takeRebalance());
    try testing.expect(hr.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!hr.show_vnode_counts);
    try testing.expect(hr.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!hr.show_ring_bar);
    try testing.expect(hr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), hr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    hr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hr, "");
    try expectRender(testing.allocator, 1, 1, HashRingView{}, "N");
}
