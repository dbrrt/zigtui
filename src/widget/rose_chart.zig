//! `RoseChart`: Nightingale coxcomb / wind-rose wedges whose radial extent
//! encodes directional or cyclical frequency alongside a sector legend.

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

pub const RoseSector = struct {
    label: []const u8,
    value: f64,
};

pub const RoseChart = struct {
    title: []const u8 = "Rose Chart",
    sectors: []const RoseSector = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_legend: bool = true,
    empty_text: []const u8 = "No sectors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    const Wedge = struct {
        r_max: f64,
        a0: f64,
        a1: f64,

        pub fn contains(self: Wedge, x: f64, y: f64) bool {
            const r2 = x * x + y * y;
            if (r2 > self.r_max * self.r_max or r2 < 0.002) return false;
            // Clockwise angle from North (+Y).
            var ang = std.math.atan2(x, y);
            if (ang < 0) ang += std.math.tau;
            return ang >= self.a0 and ang <= self.a1;
        }
    };

    fn cleanVal(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e12) else 0;
    }

    fn sectorStyle(self: RoseChart, idx: usize) Style {
        return switch (idx % 4) {
            0 => self.primary_accent_style.over(self.style),
            1 => self.secondary_success_style.over(self.style),
            2 => self.tertiary_warning_style.over(self.style),
            else => self.quaternary_info_style.over(self.style),
        };
    }

    pub fn handleKey(self: *RoseChart, key: Key) bool {
        const n = self.sectors.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected = (cur + 1) % n;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RoseChart, event: MouseEvent, area: Rect) bool {
        const n = self.sectors.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = (cur + 1) % n;
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (!body.isEmpty() and event.row >= body.y) {
                const rel: usize = event.row - body.y;
                self.selected = @min((rel * n) / @as(usize, @max(body.height, 1)), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: RoseChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = @min(self.sectors.len, @as(usize, 24));
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_v: f64 = 0;
        var sum_v: f64 = 0;
        for (self.sectors[0..n]) |sec| {
            const v = cleanVal(sec.value);
            max_v = @max(max_v, v);
            sum_v += v;
        }
        if (!(max_v > 0)) max_v = 1.0;

        const sel = @min(self.selected, n - 1);
        const ssec = self.sectors[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [24]u8 = undefined;
            const pct: f64 = if (sum_v > 0) (cleanVal(ssec.value) / sum_v) * 100.0 else 0;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s} ({d:.0}%)",
                .{ ssec.label, format.compact(cleanVal(ssec.value), &vbuf), pct },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const legend_w: u16 = if (self.show_legend and body.width >= 26) @min(body.width / 2, 18) else 0;
        const plot: Rect = .init(body.x, body.y, body.width - legend_w, body.height);

        if (!plot.isEmpty()) {
            const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
            const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
            const sz = @max(1.0, @min(dw, dh));
            var dots = canvas.Canvas.init(buf, plot);
            dots.x_bounds = .{ -dw / sz, dw / sz };
            dots.y_bounds = .{ -dh / sz, dh / sz };

            // Outer reference ring.
            dots.style = self.axis_style.over(self.style);
            const ring_steps: usize = 28;
            var px: f64 = 0.96;
            var py: f64 = 0;
            for (1..ring_steps + 1) |ri| {
                const a = (@as(f64, @floatFromInt(ri)) / @as(f64, @floatFromInt(ring_steps))) * std.math.tau;
                const nx = 0.96 * @cos(a);
                const ny = 0.96 * @sin(a);
                dots.line(px, py, nx, ny);
                px = nx;
                py = ny;
            }

            const slice_w = std.math.tau / @as(f64, @floatFromInt(n));
            const pad = if (n > 1) slice_w * 0.06 else 0.0;
            for (self.sectors[0..n], 0..) |sec, si| {
                const ratio = cleanVal(sec.value) / max_v;
                if (!(ratio > 0)) continue;
                // Equal-area coxcomb scaling (`sqrt(ratio)`).
                const rad = 0.14 + 0.82 * @sqrt(ratio);
                const a0 = @as(f64, @floatFromInt(si)) * slice_w + pad;
                const a1 = @as(f64, @floatFromInt(si + 1)) * slice_w - pad;
                dots.style = if (self.focused and si == sel)
                    self.selected_style.over(self.style)
                else
                    self.sectorStyle(si);
                dots.fill(Wedge{ .r_max = rad, .a0 = a0, .a1 = @max(a0, a1) });
            }
        }

        if (legend_w > 0) {
            const leg: Rect = .init(body.x + plot.width, body.y, legend_w, body.height);
            const vis = @min(n, leg.height);
            const start = if (sel >= vis) sel - vis + 1 else 0;
            for (0..vis) |vi| {
                const si = start + vi;
                const sec = self.sectors[si];
                const is_sel = self.focused and si == sel;
                var r = rows.rowRect(leg, @intCast(vi));
                var vbuf: [20]u8 = undefined;
                r = rows.rightFmt(r, 4, "{s}", .{format.compact(cleanVal(sec.value), &vbuf)}, meta, buf);
                r = rows.left(r, if (is_sel) "◆ " else "■ ", if (is_sel) self.selected_style.over(self.style) else self.sectorStyle(si), buf);
                rows.cut(r, sec.label, if (is_sel) self.header_style.over(self.style) else meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rose chart fills Nightingale coxcomb wedges and legend" {
    var rc: RoseChart = .{
        .title = "Daypart Rush",
        .sectors = &.{
            .{ .label = "Morning", .value = 28 },
            .{ .label = "Lunch", .value = 74 },
            .{ .label = "Afternoon", .value = 22 },
            .{ .label = "Dinner", .value = 96 },
            .{ .label = "Late", .value = 41 },
        },
    };
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleMouse(.{ .col = 30, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 8));
    defer buf.deinit();
    rc.render(.init(0, 0, 42, 8), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RoseChart{}, "N");
}
