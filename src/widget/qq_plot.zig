//! `QqPlot`: quantile-quantile Braille scatter against a `y = x` reference
//! diagonal to inspect tail skew, normality, and quantile deviations.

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

pub const QqPoint = struct {
    theoretical: f64,
    sample: f64,
};

pub const QqPlot = struct {
    title: []const u8 = "Q-Q Plot",
    points: []const QqPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    show_reference: bool = true,
    empty_text: []const u8 = "No quantiles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    point_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    outlier_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn handleKey(self: *QqPlot, key: Key) bool {
        const n = self.points.len;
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
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *QqPlot, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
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
        if (event.isLeft(.press) or event.action == .drag) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: QqPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo = clean(self.points[0].theoretical);
        var hi = lo;
        for (self.points) |pt| {
            const tx = clean(pt.theoretical);
            const sy = clean(pt.sample);
            lo = @min(lo, @min(tx, sy));
            hi = @max(hi, @max(tx, sy));
        }
        if (hi - lo < 1e-6) {
            lo -= 1;
            hi += 1;
        }
        const span = hi - lo;

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const diff = clean(sp.sample) - clean(sp.theoretical);
            var tbuf: [24]u8 = undefined;
            var sbuf: [24]u8 = undefined;
            var dbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "th={s} obs={s} Δ={s}",
                .{
                    format.compact(clean(sp.theoretical), &tbuf),
                    format.compact(clean(sp.sample), &sbuf),
                    format.compact(diff, &dbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_axes = body.width >= 6 and body.height >= 3;
        const plot: Rect = if (has_axes)
            .init(body.x + 1, body.y, body.width - 1, body.height - 1)
        else
            body;

        if (has_axes) {
            const ax_st = self.axis_style.over(self.style);
            var ry: u16 = plot.y;
            while (ry < plot.bottom()) : (ry += 1) {
                _ = buf.setCell(body.x, ry, "│", ax_st);
            }
            var rx: u16 = plot.x;
            while (rx < plot.right()) : (rx += 1) {
                _ = buf.setCell(rx, body.bottom() - 1, "─", ax_st);
            }
            _ = buf.setCell(body.x, body.bottom() - 1, "└", ax_st);
        }

        if (plot.isEmpty()) return;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ lo, hi };
        dots.y_bounds = .{ lo, hi };

        if (self.show_reference) {
            dots.style = self.axis_style.over(self.style);
            dots.line(lo, lo, hi, hi);
        }

        for (self.points, 0..) |pt, i| {
            const tx = clean(pt.theoretical);
            const sy = clean(pt.sample);
            const dev = @abs(sy - tx) / span;
            dots.style = if (dev > 0.18)
                self.outlier_warning_style.over(self.style)
            else
                self.point_accent_style.over(self.style);
            dots.point(tx, sy);
            if (i == sel) {
                const nx = std.math.clamp((tx - lo) / span, 0, 1);
                const ny = std.math.clamp((sy - lo) / span, 0, 1);
                const cx = plot.x + @as(u16, @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1)))));
                const cy = plot.y + @as(u16, @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1)))));
                const cur_st = if (self.focused) self.selected_style.over(self.style) else self.outlier_warning_style.over(self.style);
                _ = buf.setCell(cx, cy, "◆", cur_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "qq plot renders diagonal reference, points and selected cursor" {
    var qq: QqPlot = .{
        .title = "Wait Q-Q",
        .selected = 2,
        .points = &.{
            .{ .theoretical = -2.0, .sample = -2.3 },
            .{ .theoretical = -1.0, .sample = -0.9 },
            .{ .theoretical = 0.0, .sample = 0.1 },
            .{ .theoretical = 1.0, .sample = 1.1 },
            .{ .theoretical = 2.0, .sample = 2.8 },
        },
    };
    try testing.expect(qq.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 3), qq.selected);
    try testing.expect(qq.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 30, 6)));
    try testing.expectEqual(@as(usize, 0), qq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 30, 6));
    defer buf.deinit();
    qq.render(.init(0, 0, 30, 6), &buf);
    try expectRender(testing.allocator, 0, 0, qq, "");
    try expectRender(testing.allocator, 1, 1, QqPlot{}, "N");
}
