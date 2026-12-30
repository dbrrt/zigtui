//! `SunburstChart`: concentric hierarchical rings plotted with Braille sectors,
//! drill-in slice selection, and a legend sidebar.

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

pub const SunburstNode = struct {
    label: []const u8,
    value: f64,
    /// Ring index (`0` is inner ring, `1` is outer child ring, etc.).
    depth: u8 = 0,
};

pub const SunburstChart = struct {
    title: []const u8 = "Sunburst",
    nodes: []const SunburstNode = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_legend: bool = true,
    empty_text: []const u8 = "No slices",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ring0_accent_style: Style = Style.default.withFg(.cyan),
    ring1_success_style: Style = Style.default.withFg(.green),
    ring2_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        if (!std.math.isFinite(v) or !(v > 0)) return 0;
        return @min(v, 1e12);
    }

    pub fn handleKey(self: *SunburstChart, key: Key) bool {
        const n = self.nodes.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = (cur + 1) % n;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SunburstChart, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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
            const hdr: u16 = @intFromBool(self.show_header and area.height > 1);
            const body = rows.below(area, hdr);
            if (!body.isEmpty() and event.row >= body.y) {
                const idx: usize = event.row - body.y;
                if (idx < n) {
                    self.selected = idx;
                    return true;
                }
            }
        }
        return false;
    }

    pub fn render(self: SunburstChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.nodes.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_depth: u8 = 0;
        var ring_totals: [4]f64 = .{ 0, 0, 0, 0 };
        for (self.nodes) |node| {
            const d: usize = @min(node.depth, 3);
            max_depth = @max(max_depth, @as(u8, @intCast(d)));
            ring_totals[d] += clean(node.value);
        }
        const root_total = if (ring_totals[0] > 0) ring_totals[0] else 1.0;
        const sel = @min(self.selected, self.nodes.len - 1);
        const sel_node = self.nodes[sel];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const pct = @min(100.0, (clean(sel_node.value) / root_total) * 100.0);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{s} {d:.0}%", .{ sel_node.label, pct }, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const legend_w: u16 = if (self.show_legend and body.width >= 26) @min(body.width / 2, 22) else 0;
        const plot: Rect = .init(body.x, body.y, body.width - legend_w, body.height);

        if (!plot.isEmpty()) {
            const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
            const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
            const sz = @max(1.0, @min(dw, dh));
            var dots = canvas.Canvas.init(buf, plot);
            dots.x_bounds = .{ -dw / sz, dw / sz };
            dots.y_bounds = .{ -dh / sz, dh / sz };

            const rings_count: usize = @as(usize, max_depth) + 1;
            const inner_hole = 0.22;
            const ring_step = (0.96 - inner_hole) / @as(f64, @floatFromInt(rings_count));

            var cursors: [4]f64 = .{ 0, 0, 0, 0 };
            for (self.nodes, 0..) |node, idx| {
                const d: usize = @min(node.depth, 3);
                const r_tot = ring_totals[d];
                if (!(r_tot > 0)) continue;
                const frac = clean(node.value) / r_tot;
                const a0 = cursors[d] * std.math.tau;
                const a1 = (cursors[d] + frac) * std.math.tau;
                cursors[d] += frac;

                const r0 = inner_hole + @as(f64, @floatFromInt(d)) * ring_step;
                const r1 = r0 + ring_step * 0.88;

                dots.style = if (idx == sel and self.focused)
                    self.selected_style.over(self.style)
                else switch (d) {
                    0 => self.ring0_accent_style.over(self.style),
                    1 => self.ring1_success_style.over(self.style),
                    else => self.ring2_warning_style.over(self.style),
                };

                const Sector = struct {
                    r0: f64,
                    r1: f64,
                    a0: f64,
                    a1: f64,
                    pub fn contains(s: @This(), x: f64, y: f64) bool {
                        const r = std.math.hypot(x, y);
                        if (r < s.r0 or r > s.r1) return false;
                        var a = std.math.atan2(x, y);
                        if (a < 0) a += std.math.tau;
                        // Leave a narrow gap between adjacent slices when < full circle.
                        const slice_gap: f64 = if (s.a1 - s.a0 < std.math.tau - 0.05) 0.04 else 0.0;
                        return a >= s.a0 + slice_gap and a <= s.a1 - slice_gap;
                    }
                };
                dots.fill(Sector{ .r0 = r0, .r1 = r1, .a0 = a0, .a1 = a1 });
            }
        }

        if (legend_w > 0) {
            const leg: Rect = .init(body.x + plot.width, body.y, legend_w, body.height);
            const count = @min(self.nodes.len, @as(usize, leg.height));
            for (0..count) |i| {
                const node = self.nodes[i];
                const is_sel = i == sel and self.focused;
                var row = rows.rowRect(leg, i);
                const base = if (is_sel) self.selected_style.over(self.style) else self.style;
                if (is_sel) buf.fill(row, " ", base);
                const indent: []const u8 = switch (@min(node.depth, 2)) {
                    0 => "● ",
                    1 => " ↳",
                    else => "  ·",
                };
                const glyph_st = if (is_sel) base else switch (@min(node.depth, 2)) {
                    0 => self.ring0_accent_style.over(base),
                    1 => self.ring1_success_style.over(base),
                    else => self.ring2_warning_style.over(base),
                };
                var vbuf: [24]u8 = undefined;
                row = rows.left(row, indent, glyph_st, buf);
                row = rows.right(row, format.compact(clean(node.value), &vbuf), 4, self.meta_style.over(base), buf);
                rows.cut(row, node.label, base, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sunburst chart renders concentric rings, legend and selection" {
    var sb: SunburstChart = .{
        .title = "Menu Revenue",
        .nodes = &.{
            .{ .label = "Food", .value = 700, .depth = 0 },
            .{ .label = "Drinks", .value = 300, .depth = 0 },
            .{ .label = "Ramen", .value = 450, .depth = 1 },
            .{ .label = "Gyoza", .value = 250, .depth = 1 },
            .{ .label = "Sake", .value = 300, .depth = 1 },
        },
    };
    try testing.expect(sb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sb.selected);
    try testing.expect(sb.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 7)));
    try testing.expectEqual(@as(usize, 2), sb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 7));
    defer buf.deinit();
    sb.render(.init(0, 0, 36, 7), &buf);
    try expectRender(testing.allocator, 0, 0, sb, "");
    try expectRender(testing.allocator, 1, 1, SunburstChart{}, "N");
}
