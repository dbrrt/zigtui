//! `VoronoiMap`: nearest-seed 2D plane tessellation shaded by region metric
//! with Voronoi cell borders and seed markers.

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

pub const VoronoiSeed = struct {
    label: []const u8,
    x: f64,
    y: f64,
    metric: f64,
};

pub const VoronoiMap = struct {
    title: []const u8 = "Voronoi Map",
    seeds: []const VoronoiSeed = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No seeds",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_info_style: Style = Style.default.withFg(.blue),
    mid_accent_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow),
    peak_danger_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_seeds = 64;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e8, 1e8) else 0;
    }

    fn nearestSeed(seeds: []const VoronoiSeed, px: f64, py: f64) usize {
        var best_i: usize = 0;
        var best_d2: f64 = std.math.inf(f64);
        for (seeds, 0..) |s, i| {
            const dx = px - clean(s.x);
            const dy = py - clean(s.y);
            const d2 = dx * dx + dy * dy;
            if (d2 < best_d2) {
                best_d2 = d2;
                best_i = i;
            }
        }
        return best_i;
    }

    pub fn handleKey(self: *VoronoiMap, key: Key) bool {
        const n = self.seeds.len;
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

    pub fn handleMouse(self: *VoronoiMap, event: MouseEvent, area: Rect) bool {
        const lim = @min(self.seeds.len, max_seeds);
        if (lim == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press) and event.action != .drag) return false;
        const has_hdr = self.show_header and area.height > 1;
        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty() or !plot.contains(event.position())) return false;

        var x0 = clean(self.seeds[0].x);
        var x1 = x0;
        var y0 = clean(self.seeds[0].y);
        var y1 = y0;
        for (self.seeds[0..lim]) |s| {
            x0 = @min(x0, clean(s.x));
            x1 = @max(x1, clean(s.x));
            y0 = @min(y0, clean(s.y));
            y1 = @max(y1, clean(s.y));
        }
        const x_pad = @max(0.5, (x1 - x0) * 0.15);
        const y_pad = @max(0.5, (y1 - y0) * 0.15);
        x0 -= x_pad;
        x1 += x_pad;
        y0 -= y_pad;
        y1 += y_pad;

        const nx = @as(f64, @floatFromInt(event.col - plot.x)) / @as(f64, @floatFromInt(@max(plot.width - 1, 1)));
        const ny = 1.0 - (@as(f64, @floatFromInt(event.row - plot.y)) / @as(f64, @floatFromInt(@max(plot.height - 1, 1))));
        self.selected = nearestSeed(self.seeds[0..lim], x0 + nx * (x1 - x0), y0 + ny * (y1 - y0));
        return true;
    }

    pub fn render(self: VoronoiMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const lim = @min(self.seeds.len, max_seeds);
        if (lim == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }
        const seeds = self.seeds[0..lim];

        var x0 = clean(seeds[0].x);
        var x1 = x0;
        var y0 = clean(seeds[0].y);
        var y1 = y0;
        var m0 = clean(seeds[0].metric);
        var m1 = m0;
        for (seeds) |s| {
            x0 = @min(x0, clean(s.x));
            x1 = @max(x1, clean(s.x));
            y0 = @min(y0, clean(s.y));
            y1 = @max(y1, clean(s.y));
            m0 = @min(m0, clean(s.metric));
            m1 = @max(m1, clean(s.metric));
        }
        const x_pad = @max(0.5, (x1 - x0) * 0.15);
        const y_pad = @max(0.5, (y1 - y0) * 0.15);
        x0 -= x_pad;
        x1 += x_pad;
        y0 -= y_pad;
        y1 += y_pad;
        const m_span = if (m1 - m0 > 1e-6) m1 - m0 else 1.0;

        const sel = @min(self.selected, lim - 1);
        const ss = seeds[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var mbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s}",
                .{ ss.label, format.compact(clean(ss.metric), &mbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);
        const step_x = (x1 - x0) / @max(w_max, 1.0);
        const step_y = (y1 - y0) / @max(h_max, 1.0);
        const shades = [_][]const u8{ "░", "▒", "▓", "█" };

        var ry: u16 = 0;
        while (ry < plot.height) : (ry += 1) {
            const py = y1 - @as(f64, @floatFromInt(ry)) * step_y;
            var cx: u16 = 0;
            while (cx < plot.width) : (cx += 1) {
                const px = x0 + @as(f64, @floatFromInt(cx)) * step_x;
                const owner = nearestSeed(seeds, px, py);
                const right_owner = if (cx + 1 < plot.width) nearestSeed(seeds, px + step_x, py) else owner;
                const down_owner = if (ry + 1 < plot.height) nearestSeed(seeds, px, py - step_y) else owner;

                if (owner != right_owner or owner != down_owner) {
                    _ = buf.setCell(plot.x + cx, plot.y + ry, "·", self.border_style.over(self.style));
                } else {
                    const norm = std.math.clamp((clean(seeds[owner].metric) - m0) / m_span, 0, 0.999);
                    const lvl: usize = @intFromFloat(@floor(norm * 4.0));
                    const st = switch (lvl) {
                        0 => self.low_info_style.over(self.style),
                        1 => self.mid_accent_style.over(self.style),
                        2 => self.high_warning_style.over(self.style),
                        else => self.peak_danger_style.over(self.style),
                    };
                    _ = buf.setCell(plot.x + cx, plot.y + ry, shades[lvl], st);
                }
            }
        }

        // Overlay seed markers.
        for (seeds, 0..) |s, si| {
            const nx = std.math.clamp((clean(s.x) - x0) / (x1 - x0), 0, 1);
            const ny = std.math.clamp((clean(s.y) - y0) / (y1 - y0), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const is_sel = self.focused and si == sel;
            const mst = if (is_sel) self.selected_style.over(self.style) else self.header_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, if (is_sel) "◆" else "●", mst);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "voronoi map tessellates nearest-seed zones and selects clicked region" {
    var vm: VoronoiMap = .{
        .title = "Delivery Zones",
        .seeds = &.{
            .{ .label = "SoHo", .x = 2, .y = 6, .metric = 18 },
            .{ .label = "Midtown", .x = 6, .y = 8, .metric = 32 },
            .{ .label = "Chelsea", .x = 2, .y = 2, .metric = 24 },
            .{ .label = "East", .x = 8, .y = 3, .metric = 41 },
        },
    };
    try testing.expect(vm.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), vm.selected);
    try testing.expect(vm.handleMouse(.{ .col = 4, .row = 5, .button = .left, .action = .press }, .init(0, 0, 32, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 7));
    defer buf.deinit();
    vm.render(.init(0, 0, 32, 7), &buf);
    try expectRender(testing.allocator, 0, 0, vm, "");
    try expectRender(testing.allocator, 1, 1, VoronoiMap{}, "N");
}
