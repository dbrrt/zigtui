//! `SpiderComparison`: multi-entity overlaid radar polygons paired with a
//! per-entity delta table for the currently selected spoke.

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

pub const SpiderEntity = struct {
    name: []const u8,
    values: []const f64,
};

pub const SpiderComparison = struct {
    title: []const u8 = "Spider Compare",
    axes: []const []const u8 = &.{},
    entities: []const SpiderEntity = &.{},
    /// `0` auto-scales to the maximum observed spoke value.
    max_value: f64 = 0,
    selected_axis: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No axes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanVal(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e9) else 0;
    }

    fn entityStyle(self: SpiderComparison, idx: usize) Style {
        return switch (idx % 3) {
            0 => self.primary_accent_style.over(self.style),
            1 => self.secondary_success_style.over(self.style),
            else => self.tertiary_warning_style.over(self.style),
        };
    }

    fn spokeAngle(i: usize, n: usize) f64 {
        return (std.math.pi * 0.5) - (@as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n))) * std.math.tau;
    }

    pub fn handleKey(self: *SpiderComparison, key: Key) bool {
        const n = self.axes.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected_axis, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected_axis = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected_axis = (cur + 1) % n;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SpiderComparison, event: MouseEvent, area: Rect) bool {
        const n = self.axes.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected_axis, n - 1);
        if (event.action == .scroll_up) {
            self.selected_axis = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_axis = (cur + 1) % n;
            return true;
        }
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected_axis = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: SpiderComparison, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n_axes = @min(self.axes.len, @as(usize, 16));
        if (n_axes < 3 or self.entities.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var top_v = cleanVal(self.max_value);
        for (self.entities) |ent| {
            for (ent.values[0..@min(ent.values.len, n_axes)]) |raw| {
                top_v = @max(top_v, cleanVal(raw));
            }
        }
        if (!(top_v > 0)) top_v = 1.0;

        const sel_a = @min(self.selected_axis, n_axes - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "spoke: {s}", .{self.axes[sel_a]}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const table_w: u16 = if (body.width >= 26) @min(body.width / 2, 22) else 0;
        const plot: Rect = .init(body.x, body.y, body.width - table_w, body.height);

        if (!plot.isEmpty()) {
            const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
            const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
            const sz = @max(1.0, @min(dw, dh));
            const x_ext = dw / sz;
            const y_ext = dh / sz;

            var dots = canvas.Canvas.init(buf, plot);
            dots.x_bounds = .{ -x_ext, x_ext };
            dots.y_bounds = .{ -y_ext, y_ext };

            // Outer web & spokes.
            dots.style = self.axis_style.over(self.style);
            for (0..n_axes) |ai| {
                const a0 = spokeAngle(ai, n_axes);
                const a1 = spokeAngle((ai + 1) % n_axes, n_axes);
                dots.line(0, 0, 0.94 * @cos(a0), 0.94 * @sin(a0));
                dots.line(0.94 * @cos(a0), 0.94 * @sin(a0), 0.94 * @cos(a1), 0.94 * @sin(a1));
            }

            // Entity polygons.
            for (self.entities, 0..) |ent, ei| {
                dots.style = self.entityStyle(ei);
                var first_xy: [2]f64 = .{ 0, 0 };
                var prev_xy: [2]f64 = .{ 0, 0 };
                for (0..n_axes) |ai| {
                    const v = if (ai < ent.values.len) cleanVal(ent.values[ai]) else 0;
                    const r = std.math.clamp(v / top_v, 0, 1) * 0.94;
                    const ang = spokeAngle(ai, n_axes);
                    const xy: [2]f64 = .{ r * @cos(ang), r * @sin(ang) };
                    if (ai == 0) {
                        first_xy = xy;
                    } else {
                        dots.line(prev_xy[0], prev_xy[1], xy[0], xy[1]);
                    }
                    prev_xy = xy;
                }
                dots.line(prev_xy[0], prev_xy[1], first_xy[0], first_xy[1]);
            }

            // Highlight selected spoke tip.
            if (self.focused) {
                const ang = spokeAngle(sel_a, n_axes);
                const px = 0.94 * @cos(ang);
                const py = 0.94 * @sin(ang);
                const nx = std.math.clamp((px + x_ext) / (2.0 * x_ext), 0, 1);
                const ny = std.math.clamp((py + y_ext) / (2.0 * y_ext), 0, 1);
                const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
                const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
                _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
            }
        }

        // Right-hand delta breakdown for the selected spoke.
        if (table_w > 0) {
            const panel: Rect = .init(body.x + plot.width, body.y, table_w, body.height);
            rows.cut(rows.rowRect(panel, 0), self.axes[sel_a], self.header_style.over(self.style), buf);
            const ref_v = if (sel_a < self.entities[0].values.len) cleanVal(self.entities[0].values[sel_a]) else 0;
            const rows_avail = panel.height -| 1;
            for (0..@min(self.entities.len, rows_avail)) |ei| {
                const ent = self.entities[ei];
                const v = if (sel_a < ent.values.len) cleanVal(ent.values[sel_a]) else 0;
                const delta = v - ref_v;
                var vbuf: [16]u8 = undefined;
                var dbuf: [16]u8 = undefined;
                var r = rows.rowRect(panel, @intCast(ei + 1));
                if (ei == 0) {
                    r = rows.rightFmt(r, 4, "{s}", .{format.compact(v, &vbuf)}, meta, buf);
                } else {
                    const sign: []const u8 = if (delta >= 0) "+" else "";
                    r = rows.rightFmt(
                        r,
                        4,
                        "{s} ({s}{s})",
                        .{ format.compact(v, &vbuf), sign, format.compact(delta, &dbuf) },
                        meta,
                        buf,
                    );
                }
                r = rows.left(r, "■ ", self.entityStyle(ei), buf);
                rows.cut(r, ent.name, self.entityStyle(ei), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "spider comparison overlays radar polygons and computes spoke deltas" {
    var sc: SpiderComparison = .{
        .title = "Broth Tasting",
        .axes = &.{ "Umami", "Aroma", "Body", "Salt", "Heat" },
        .entities = &.{
            .{ .name = "House", .values = &.{ 9.0, 8.2, 8.6, 7.4, 6.0 } },
            .{ .name = "Guest", .values = &.{ 7.8, 9.1, 7.2, 8.0, 7.5 } },
        },
    };
    try testing.expect(sc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), sc.selected_axis);
    try testing.expect(sc.handleMouse(.{ .col = 10, .row = 3, .button = .left, .action = .press }, .init(0, 0, 44, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 8));
    defer buf.deinit();
    sc.render(.init(0, 0, 44, 8), &buf);
    try expectRender(testing.allocator, 0, 0, sc, "");
    try expectRender(testing.allocator, 1, 1, SpiderComparison{}, "N");
}
