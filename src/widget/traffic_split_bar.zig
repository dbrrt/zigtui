//! `TrafficSplitBar`: weighted routing proportion slider/bar (`90% stable /
//! 10% canary / shadow`) with live RPS readout and step adjustment keys.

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

pub const TrafficSplitBar = struct {
    route_name: []const u8 = "Ingress: api.bistro.io/orders",
    stable_label: []const u8 = "stable v2.8",
    canary_label: []const u8 = "canary v2.9",
    canary_weight_pct: u8 = 15,
    shadow_weight_pct: u8 = 5,
    step_pct: u8 = 5,
    total_rps: u32 = 2400,
    apply_requested: bool = false,
    show_rps: bool = true,
    show_shadow: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green).withBold(),
    canary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    shadow_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn clampedCanaryPct(self: TrafficSplitBar) u8 {
        return @min(self.canary_weight_pct, 100);
    }

    pub fn stableWeightPct(self: TrafficSplitBar) u8 {
        return 100 - self.clampedCanaryPct();
    }

    pub fn canaryRps(self: TrafficSplitBar) u32 {
        const tot: u64 = self.total_rps;
        return @intCast((tot * self.clampedCanaryPct()) / 100);
    }

    pub fn takeApply(self: *TrafficSplitBar) bool {
        const a = self.apply_requested;
        self.apply_requested = false;
        return a;
    }

    pub fn handleKey(self: *TrafficSplitBar, key: Key) bool {
        if (!self.focused) return false;
        const step: u8 = @max(@min(self.step_pct, 50), 1);
        const cur = self.clampedCanaryPct();
        if (key.is(.left) or key.matches('h', .{})) {
            self.canary_weight_pct = cur -| step;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.canary_weight_pct = @min(cur +| step, 100);
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_rps = !self.show_rps;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_shadow = !self.show_shadow;
            return true;
        }
        if (key.is(.enter)) {
            self.apply_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TrafficSplitBar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const step: u8 = @max(@min(self.step_pct, 50), 1);
        const cur = self.clampedCanaryPct();
        if (event.action == .scroll_up) {
            self.canary_weight_pct = @min(cur +| step, 100);
            return true;
        }
        if (event.action == .scroll_down) {
            self.canary_weight_pct = cur -| step;
            return true;
        }
        if (event.isLeft(.press)) {
            if (area.width <= 4) {
                self.canary_weight_pct = 50;
                return true;
            }
            const rel: u32 = event.col -| (area.x + 2);
            const span: u32 = area.width - 4;
            const pct: u32 = @min((rel * 100) / @max(span, 1), 100);
            self.canary_weight_pct = @intCast(100 - pct);
            return true;
        }
        return false;
    }

    pub fn render(self: TrafficSplitBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const stb_st = self.stable_success_style.over(self.style);
        const can_st = self.canary_warning_style.over(self.style);
        const shd_st = self.shadow_info_style.over(self.style);
        const meta = self.meta_style.over(self.style);
        const can_pct = self.clampedCanaryPct();
        const stb_pct = 100 - can_pct;

        var row_idx: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, row_idx);
            if (self.show_rps) {
                hdr = rows.rightFmt(hdr, 6, " {d} rps", .{self.total_rps}, shd_st, buf);
            }
            hdr = rows.left(
                hdr,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.route_name, self.header_style.over(self.style), buf);
            row_idx += 1;
        }

        if (row_idx >= area.height) return;
        const bar_row = rows.rowRect(area, row_idx);
        row_idx += 1;
        if (bar_row.width <= 4) {
            var pct_buf: [8]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pct_buf, "{d}%", .{can_pct}) catch "%";
            rows.cut(bar_row, ptxt, can_st, buf);
            return;
        }

        _ = buf.setCell(bar_row.x, bar_row.y, "◂", meta);
        _ = buf.setCell(bar_row.x + bar_row.width - 1, bar_row.y, "▸", meta);
        const bar_w: u16 = bar_row.width - 2;
        const stb_cells: u16 = @intCast((@as(u32, bar_w) * stb_pct) / 100);
        var c: u16 = 0;
        while (c < bar_w) : (c += 1) {
            const is_stb = c < stb_cells;
            _ = buf.setCell(
                bar_row.x + 1 + c,
                bar_row.y,
                if (is_stb) "█" else "▓",
                if (is_stb) stb_st else can_st,
            );
        }

        if (row_idx >= area.height) return;
        var leg = rows.rowRect(area, row_idx);
        row_idx += 1;
        if (self.show_shadow) {
            leg = rows.rightFmt(leg, 6, " shadow:{d}%", .{@min(self.shadow_weight_pct, 100)}, shd_st, buf);
        }
        leg = rows.left(leg, "█ ", stb_st, buf);
        var sbuf: [40]u8 = undefined;
        const stxt = std.fmt.bufPrint(&sbuf, "{s} {d}%  ", .{ self.stable_label, stb_pct }) catch self.stable_label;
        leg = rows.left(leg, stxt, self.label_style.over(self.style), buf);
        leg = rows.left(leg, "▓ ", can_st, buf);
        var cbuf: [40]u8 = undefined;
        const ctxt = std.fmt.bufPrint(&cbuf, "{s} {d}%", .{ self.canary_label, can_pct }) catch self.canary_label;
        rows.cut(leg, ctxt, can_st, buf);

        if (row_idx < area.height and self.show_rps) {
            const can_rps = self.canaryRps();
            const stb_rps = self.total_rps -| can_rps;
            var rps_row = rows.rowRect(area, row_idx);
            rps_row = rows.right(rps_row, "[h/l:split · Enter:apply]", 6, meta, buf);
            var rbuf: [48]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "stable:{d} rps · canary:{d} rps", .{ stb_rps, can_rps }) catch "";
            rows.cut(rps_row, rtxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "traffic split bar adjusts canary weight and computes rps shares" {
    var ts: TrafficSplitBar = .{
        .canary_weight_pct = 10,
        .step_pct = 5,
        .total_rps = 2000,
    };
    try testing.expectEqual(@as(u8, 90), ts.stableWeightPct());
    try testing.expectEqual(@as(u32, 200), ts.canaryRps());
    try testing.expect(ts.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(u8, 15), ts.canary_weight_pct);
    try testing.expect(ts.handleKey(.{ .code = .enter }));
    try testing.expect(ts.takeApply());
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!ts.show_rps);
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ts.show_shadow);
    try testing.expect(ts.handleMouse(.{ .col = 20, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 4)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 4));
    defer buf.deinit();
    ts.render(.init(0, 0, 56, 4), &buf);
    try expectRender(testing.allocator, 0, 0, ts, "");
    try expectRender(testing.allocator, 1, 1, TrafficSplitBar{}, "1");
}
