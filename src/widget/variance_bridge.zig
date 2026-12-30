//! `VarianceBridge`: horizontal plan-to-actual waterfall decomposition bars
//! highlighting favorable (`+`) and unfavorable (`-`) driver deltas.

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

pub const VarianceDriver = struct {
    label: []const u8,
    delta: f64,
};

pub const VarianceBridge = struct {
    title: []const u8 = "Variance Bridge",
    plan_label: []const u8 = "Plan",
    actual_label: []const u8 = "Actual",
    plan_value: f64 = 0,
    drivers: []const VarianceDriver = &.{},
    unit: []const u8 = "",
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No variance",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    anchor_info_style: Style = Style.default.withFg(.cyan).withBold(),
    favorable_success_style: Style = Style.default.withFg(.green).withBold(),
    adverse_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    pub fn actualValue(self: VarianceBridge) f64 {
        var acc = clean(self.plan_value);
        for (self.drivers) |d| acc += clean(d.delta);
        return acc;
    }

    pub fn rowCount(self: VarianceBridge) usize {
        return if (self.drivers.len == 0) 0 else self.drivers.len + 2;
    }

    pub fn handleKey(self: *VarianceBridge, key: Key) bool {
        const n = self.rowCount();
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

    pub fn handleMouse(self: *VarianceBridge, event: MouseEvent, area: Rect) bool {
        const n = self.rowCount();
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

    pub fn render(self: VarianceBridge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const total_rows = self.rowCount();
        if (total_rows == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const plan = clean(self.plan_value);
        const actual = self.actualValue();
        const net_var = actual - plan;

        var lo = @min(0.0, @min(plan, actual));
        var hi = @max(0.0, @max(plan, actual));
        var running = plan;
        for (self.drivers) |d| {
            running += clean(d.delta);
            lo = @min(lo, running);
            hi = @max(hi, running);
        }
        const span = if (hi - lo > 1e-9) hi - lo else 1.0;

        const sel = @min(self.selected, total_rows - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var pbuf: [20]u8 = undefined;
            var abuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}->{s}{s} ({s}{s})",
                .{
                    format.compact(plan, &pbuf),
                    format.compact(actual, &abuf),
                    self.unit,
                    if (net_var >= 0) "+" else "",
                    format.compact(net_var, &vbuf),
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
        const track_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < total_rows) : (r += 1) {
            const idx = top + r;
            const is_sel = (idx == sel) and self.focused;
            const row_y = body.y + r;

            _ = buf.setCell(
                body.x,
                row_y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var lbl: []const u8 = self.plan_label;
            var seg_lo: f64 = 0;
            var seg_hi: f64 = plan;
            var val_disp: f64 = plan;
            var signed = false;
            var bar_st = self.anchor_info_style.over(self.style);
            var bar_glyph: []const u8 = "█";

            if (idx == 0) {
                seg_lo = @min(0.0, plan);
                seg_hi = @max(0.0, plan);
            } else if (idx == total_rows - 1) {
                lbl = self.actual_label;
                seg_lo = @min(0.0, actual);
                seg_hi = @max(0.0, actual);
                val_disp = actual;
            } else {
                var pre = plan;
                for (0..idx - 1) |di| pre += clean(self.drivers[di].delta);
                const drv = self.drivers[idx - 1];
                const d = clean(drv.delta);
                const post = pre + d;
                lbl = drv.label;
                seg_lo = @min(pre, post);
                seg_hi = @max(pre, post);
                val_disp = d;
                signed = true;
                if (d >= 0) {
                    bar_st = self.favorable_success_style.over(self.style);
                    bar_glyph = "█";
                } else {
                    bar_st = self.adverse_danger_style.over(self.style);
                    bar_glyph = "▒";
                }
            }

            var rem: Rect = .init(body.x + 2, row_y, body.width - 2, 1);
            var vbuf: [20]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s}{s}{s}",
                .{
                    if (signed and val_disp >= 0) "+" else "",
                    format.compact(val_disp, &vbuf),
                    self.unit,
                },
                bar_st,
                buf,
            );

            if (rem.width >= 16) {
                const lbl_w: u16 = @min(@as(u16, 10), rem.width / 3);
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
                rows.cut(.init(rem.x, row_y, lbl_w, 1), lbl, lbl_st, buf);

                const bx = rem.x + lbl_w + 1;
                const bw = rem.width - lbl_w - 1;
                const c0: u16 = @intFromFloat(@floor(std.math.clamp((seg_lo - lo) / span, 0, 1) * @as(f64, @floatFromInt(bw - 1))));
                const c1: u16 = @intFromFloat(@ceil(std.math.clamp((seg_hi - lo) / span, 0, 1) * @as(f64, @floatFromInt(bw - 1))));
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    if (bi >= c0 and bi <= c1) {
                        _ = buf.setCell(bx + bi, row_y, bar_glyph, bar_st);
                    } else {
                        _ = buf.setCell(bx + bi, row_y, "·", track_st);
                    }
                }
            } else {
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
                rows.cut(rem, lbl, lbl_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "variance bridge decomposes plan-to-actual driver deltas" {
    var vb: VarianceBridge = .{
        .title = "Margin Bridge ($k)",
        .plan_value = 120,
        .unit = "k",
        .drivers = &.{
            .{ .label = "Covers", .delta = 22 },
            .{ .label = "Seafood", .delta = -14 },
            .{ .label = "Wine Mix", .delta = 9 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 137.0), vb.actualValue(), 1e-6);
    try testing.expect(vb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vb.selected);
    try testing.expect(vb.handleMouse(.{ .col = 10, .row = 3, .button = .left, .action = .press }, .init(0, 0, 44, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 7));
    defer buf.deinit();
    vb.render(.init(0, 0, 44, 7), &buf);
    try expectRender(testing.allocator, 0, 0, vb, "");
    try expectRender(testing.allocator, 1, 1, VarianceBridge{}, "N");
}
