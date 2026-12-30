//! `PhasePortrait`: state-space trajectory (`x` vs `dx/dt`) with zero-velocity
//! nullclines and equilibrium attractor marker.

const canvas = @import("canvas.zig");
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

pub const PhaseState = struct {
    x: f64,
    dxdt: f64,
};

pub const PhasePortrait = struct {
    title: []const u8 = "Phase Portrait",
    trajectory: []const PhaseState = &.{},
    equilibrium_x: f64 = 0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No trajectory",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    orbit_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    attractor_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn handleKey(self: *PhasePortrait, key: Key) bool {
        const n = self.trajectory.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PhasePortrait, event: MouseEvent, area: Rect) bool {
        const n = self.trajectory.len;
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
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: PhasePortrait, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.trajectory.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const eq_x = clean(self.equilibrium_x);
        var x_lo = eq_x;
        var x_hi = eq_x;
        var v_lo: f64 = 0;
        var v_hi: f64 = 0;
        for (self.trajectory) |st| {
            const xv = clean(st.x);
            const vv = clean(st.dxdt);
            x_lo = @min(x_lo, xv);
            x_hi = @max(x_hi, xv);
            v_lo = @min(v_lo, vv);
            v_hi = @max(v_hi, vv);
        }
        const x_pad = @max(0.5, (x_hi - x_lo) * 0.08);
        const v_pad = @max(0.5, (v_hi - v_lo) * 0.08);
        x_lo -= x_pad;
        x_hi += x_pad;
        v_lo -= v_pad;
        v_hi += v_pad;

        const sel = @min(self.selected, self.trajectory.len - 1);
        const sp = self.trajectory[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var xbuf: [20]u8 = undefined;
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "x={s} dx/dt={s}",
                .{
                    format.compact(clean(sp.x), &xbuf),
                    format.compact(clean(sp.dxdt), &vbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ x_lo, x_hi };
        dots.y_bounds = .{ v_lo, v_hi };

        // Nullclines (`dx/dt = 0` horizontal, `x = eq_x` vertical).
        dots.style = self.axis_style.over(self.style);
        dots.line(x_lo, 0, x_hi, 0);
        dots.line(eq_x, v_lo, eq_x, v_hi);

        // State-space trajectory.
        dots.style = self.orbit_accent_style.over(self.style);
        var prev = self.trajectory[0];
        dots.point(clean(prev.x), clean(prev.dxdt));
        for (self.trajectory[1..]) |cur| {
            dots.line(clean(prev.x), clean(prev.dxdt), clean(cur.x), clean(cur.dxdt));
            prev = cur;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Equilibrium attractor (`x = eq_x, dx/dt = 0`).
        const eq_nx = std.math.clamp((eq_x - x_lo) / (x_hi - x_lo), 0, 1);
        const eq_ny = std.math.clamp((0.0 - v_lo) / (v_hi - v_lo), 0, 1);
        const eq_cx: u16 = @intFromFloat(@round(eq_nx * w_max));
        const eq_cy: u16 = @intFromFloat(@round((1.0 - eq_ny) * h_max));
        _ = buf.setCell(plot.x + eq_cx, plot.y + eq_cy, "●", self.attractor_success_style.over(self.style));

        // Selected state cursor.
        if (self.focused) {
            const nx = std.math.clamp((clean(sp.x) - x_lo) / (x_hi - x_lo), 0, 1);
            const ny = std.math.clamp((clean(sp.dxdt) - v_lo) / (v_hi - v_lo), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "phase portrait plots x versus dx/dt spiral into equilibrium" {
    var pp: PhasePortrait = .{
        .title = "Thermostat Orbit",
        .equilibrium_x = 62.0,
        .trajectory = &.{
            .{ .x = 54.0, .dxdt = 4.2 },
            .{ .x = 60.0, .dxdt = 3.1 },
            .{ .x = 65.5, .dxdt = 0.2 },
            .{ .x = 63.8, .dxdt = -1.6 },
            .{ .x = 61.2, .dxdt = -0.5 },
            .{ .x = 62.0, .dxdt = 0.0 },
        },
    };
    try testing.expect(pp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), pp.selected);
    try testing.expect(pp.handleMouse(.{ .col = 14, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    pp.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, pp, "");
    try expectRender(testing.allocator, 1, 1, PhasePortrait{}, "N");
}
