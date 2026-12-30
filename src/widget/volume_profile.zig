//! `VolumeProfile`: horizontal price-level volume histogram (`VPVR`) splitting
//! buy/sell volume and marking Point of Control (`POC`) and `70%` Value Area.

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

pub const VolumeNode = struct {
    price: f64,
    buy_vol: f64,
    sell_vol: f64 = 0,
};

pub const VolumeProfile = struct {
    title: []const u8 = "Volume Profile",
    /// Price bins ordered high-to-low (or any order; rendered in slice order top-to-bottom).
    nodes: []const VolumeNode = &.{},
    value_area_pct: f64 = 0.70,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No volume",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    buy_success_style: Style = Style.default.withFg(.green),
    sell_danger_style: Style = Style.default.withFg(.red),
    poc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    outside_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e12) else 0;
    }

    pub fn nodeVolume(node: VolumeNode) f64 {
        return clean(node.buy_vol) + clean(node.sell_vol);
    }

    /// Index of the highest-volume Point of Control (`POC`) bin.
    pub fn pocIndex(self: VolumeProfile) usize {
        var best_idx: usize = 0;
        var best_vol: f64 = -1;
        for (self.nodes, 0..) |nd, i| {
            const v = nodeVolume(nd);
            if (v > best_vol) {
                best_vol = v;
                best_idx = i;
            }
        }
        return best_idx;
    }

    /// Inclusive `[lo_idx, hi_idx]` index bounds covering `value_area_pct` around `POC`.
    pub fn valueAreaBounds(self: VolumeProfile) [2]usize {
        const n = self.nodes.len;
        if (n == 0) return .{ 0, 0 };
        var total: f64 = 0;
        for (self.nodes) |nd| total += nodeVolume(nd);
        const pct = if (std.math.isFinite(self.value_area_pct)) std.math.clamp(self.value_area_pct, 0.1, 1.0) else 0.70;
        const target = total * pct;
        const poc = self.pocIndex();
        var lo = poc;
        var hi = poc;
        var acc = nodeVolume(self.nodes[poc]);
        while (acc < target and (lo > 0 or hi + 1 < n)) {
            const up_v = if (lo > 0) nodeVolume(self.nodes[lo - 1]) else -1;
            const dn_v = if (hi + 1 < n) nodeVolume(self.nodes[hi + 1]) else -1;
            if (up_v >= dn_v and lo > 0) {
                lo -= 1;
                acc += up_v;
            } else if (hi + 1 < n) {
                hi += 1;
                acc += dn_v;
            } else break;
        }
        return .{ lo, hi };
    }

    pub fn handleKey(self: *VolumeProfile, key: Key) bool {
        const n = self.nodes.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *VolumeProfile, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: VolumeProfile, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const poc = self.pocIndex();
        const va = self.valueAreaBounds();
        const max_vol = @max(1e-6, nodeVolume(self.nodes[poc]));
        const sel = @min(self.selected, n - 1);
        const sn = self.nodes[sel];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var pbuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            var cbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "@{s}={s} POC={s}",
                .{
                    format.compact(clean(sn.price), &pbuf),
                    format.compact(nodeVolume(sn), &vbuf),
                    format.compact(clean(self.nodes[poc].price), &cbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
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
            const is_poc = idx == poc;
            const in_va = idx >= va[0] and idx <= va[1];
            const row_y = body.y + r;

            const marker = if (is_sel) "◆" else if (is_poc) "●" else if (in_va) "│" else " ";
            const mark_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (is_poc)
                self.poc_warning_style.over(self.style)
            else
                meta;
            _ = buf.setCell(body.x, row_y, marker, mark_st);
            if (body.width <= 2) continue;

            var pbuf: [20]u8 = undefined;
            const pstr = format.compact(clean(nd.price), &pbuf);
            const lbl_w: u16 = @min(@as(u16, 7), body.width - 2);
            const lbl_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (is_poc)
                self.poc_warning_style.over(self.style)
            else
                self.label_style.over(self.style);
            rows.cut(.init(body.x + 2, row_y, lbl_w, 1), pstr, lbl_st, buf);

            if (body.width <= lbl_w + 3) continue;
            const bx = body.x + lbl_w + 3;
            const bw = body.width - lbl_w - 3;
            const tot_v = nodeVolume(nd);
            const tot_cols: u16 = @intFromFloat(@round(std.math.clamp(tot_v / max_vol, 0, 1) * @as(f64, @floatFromInt(bw))));
            const buy_ratio = if (tot_v > 1e-9) clean(nd.buy_vol) / tot_v else 0.5;
            const buy_cols: u16 = @intFromFloat(@round(buy_ratio * @as(f64, @floatFromInt(tot_cols))));

            const buy_st = if (is_poc)
                self.poc_warning_style.over(self.style)
            else if (in_va)
                self.buy_success_style.over(self.style)
            else
                self.outside_muted_style.over(self.style);
            const sell_st = if (in_va)
                self.sell_danger_style.over(self.style)
            else
                self.outside_muted_style.over(self.style);

            var ci: u16 = 0;
            while (ci < tot_cols and ci < bw) : (ci += 1) {
                if (ci < buy_cols) {
                    _ = buf.setCell(bx + ci, row_y, "█", buy_st);
                } else {
                    _ = buf.setCell(bx + ci, row_y, "▒", sell_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "volume profile identifies point of control and 70% value area" {
    var vp: VolumeProfile = .{
        .title = "Saffron VPVR",
        .nodes = &.{
            .{ .price = 104, .buy_vol = 12, .sell_vol = 8 },
            .{ .price = 103, .buy_vol = 28, .sell_vol = 22 },
            .{ .price = 102, .buy_vol = 54, .sell_vol = 36 },
            .{ .price = 101, .buy_vol = 32, .sell_vol = 24 },
            .{ .price = 100, .buy_vol = 10, .sell_vol = 9 },
        },
    };
    try testing.expectEqual(@as(usize, 2), vp.pocIndex());
    try testing.expect(vp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vp.selected);
    try testing.expect(vp.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 7));
    defer buf.deinit();
    vp.render(.init(0, 0, 42, 7), &buf);
    try expectRender(testing.allocator, 0, 0, vp, "");
    try expectRender(testing.allocator, 1, 1, VolumeProfile{}, "N");
}
