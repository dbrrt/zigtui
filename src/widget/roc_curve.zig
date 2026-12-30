//! `RocCurve`: receiver operating characteristic plot of true-positive against
//! false-positive rate with diagonal baseline, AUC readout, and threshold cursor.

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

pub const RocPoint = struct {
    fpr: f64,
    tpr: f64,
    threshold: f64 = 0.5,
};

pub const RocCurve = struct {
    label: []const u8 = "ROC",
    points: []const RocPoint = &.{},
    selected: usize = 0,
    show_baseline: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ROC points",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn unit(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    /// Trapezoidal area under the curve across `points` ordered by FPR.
    pub fn auc(self: RocCurve) f64 {
        if (self.points.len < 2) return 0;
        var sum: f64 = 0;
        var prev = self.points[0];
        for (self.points[1..]) |pt| {
            const x0 = unit(prev.fpr);
            const x1 = unit(pt.fpr);
            if (x1 >= x0) {
                sum += (x1 - x0) * (unit(prev.tpr) + unit(pt.tpr)) * 0.5;
            }
            prev = pt;
        }
        return std.math.clamp(sum, 0, 1);
    }

    /// Left/Right moves the threshold cursor along the ROC curve.
    pub fn handleKey(self: *RocCurve, key: Key) bool {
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

    pub fn handleMouse(self: *RocCurve, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const plot = self.plotArea(area);
        if (plot.isEmpty() or event.col < plot.x) return false;
        const target_fpr = @as(f64, @floatFromInt(event.col - plot.x)) / @as(f64, @floatFromInt(@max(plot.width - 1, 1)));
        var best: usize = 0;
        var best_dist: f64 = 2.0;
        for (self.points, 0..) |pt, i| {
            const d = @abs(unit(pt.fpr) - target_fpr);
            if (d < best_dist) {
                best_dist = d;
                best = i;
            }
        }
        self.selected = best;
        return true;
    }

    fn plotArea(self: RocCurve, area: Rect) Rect {
        const top: u16 = @intFromBool(self.show_header and area.height >= 3);
        const bottom: u16 = @intFromBool(area.height >= 4);
        const left_gutter: u16 = if (area.width >= 8) 4 else 0;
        return .init(
            area.x + left_gutter,
            area.y + top,
            area.width -| left_gutter,
            area.height -| (top + bottom),
        );
    }

    pub fn render(self: RocCurve, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const axis = self.axis_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.selected, self.points.len - 1);
        const sel_pt = self.points[cur];

        if (self.show_header and area.height >= 3) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "AUC {d:.2}  t={d:.2}",
                .{ self.auc(), unit(sel_pt.threshold) },
                meta,
                buf,
            );
            rows.cut(hdr, self.label, self.header_style.over(self.style), buf);
        }

        const plot = self.plotArea(area);
        if (plot.isEmpty()) return;

        if (plot.x > area.x) {
            _ = buf.setString(area.x, plot.y, "1.0│", 4, axis);
            if (plot.height >= 3) _ = buf.setString(area.x, plot.y + plot.height / 2, "0.5│", 4, axis);
            if (plot.height >= 2) _ = buf.setString(area.x, plot.bottom() - 1, "0.0│", 4, axis);
            var ry: u16 = 0;
            while (ry < plot.height) : (ry += 1) {
                _ = buf.setCell(plot.x - 1, plot.y + ry, "│", axis);
            }
        }

        if (self.show_baseline) {
            var x_col: u16 = 0;
            while (x_col < plot.width) : (x_col += 1) {
                const frac = @as(f64, @floatFromInt(x_col)) / @as(f64, @floatFromInt(@max(plot.width - 1, 1)));
                const y_off: u16 = @intFromFloat(@round((1.0 - frac) * @as(f64, @floatFromInt(plot.height - 1))));
                _ = buf.setCell(plot.x + x_col, plot.y + @min(y_off, plot.height - 1), "·", axis);
            }
        }

        const curve_st = self.curve_accent_style.over(self.style);
        var prev_xy: ?struct { x: u16, y: u16 } = null;
        for (self.points) |pt| {
            const px: u16 = @intFromFloat(@round(unit(pt.fpr) * @as(f64, @floatFromInt(plot.width - 1))));
            const py: u16 = @intFromFloat(@round((1.0 - unit(pt.tpr)) * @as(f64, @floatFromInt(plot.height - 1))));
            const cx = @min(px, plot.width - 1);
            const cy = @min(py, plot.height - 1);
            if (prev_xy) |p| {
                const steps: u16 = @max(if (cx >= p.x) cx - p.x else p.x - cx, if (cy >= p.y) cy - p.y else p.y - cy);
                if (steps > 1) {
                    var s: u16 = 1;
                    while (s < steps) : (s += 1) {
                        const t = @as(f64, @floatFromInt(s)) / @as(f64, @floatFromInt(steps));
                        const ix: u16 = @intFromFloat(@round(@as(f64, @floatFromInt(p.x)) + t * (@as(f64, @floatFromInt(cx)) - @as(f64, @floatFromInt(p.x)))));
                        const iy: u16 = @intFromFloat(@round(@as(f64, @floatFromInt(p.y)) + t * (@as(f64, @floatFromInt(cy)) - @as(f64, @floatFromInt(p.y)))));
                        _ = buf.setCell(plot.x + @min(ix, plot.width - 1), plot.y + @min(iy, plot.height - 1), "•", curve_st);
                    }
                }
            }
            _ = buf.setCell(plot.x + cx, plot.y + cy, "•", curve_st);
            prev_xy = .{ .x = cx, .y = cy };
        }

        const sel_x: u16 = @min(@as(u16, @intFromFloat(@round(unit(sel_pt.fpr) * @as(f64, @floatFromInt(plot.width - 1))))), plot.width - 1);
        const sel_y: u16 = @min(@as(u16, @intFromFloat(@round((1.0 - unit(sel_pt.tpr)) * @as(f64, @floatFromInt(plot.height - 1))))), plot.height - 1);
        const cur_st = if (self.focused) self.selected_style.over(self.style) else curve_st;
        _ = buf.setCell(plot.x + sel_x, plot.y + sel_y, "◆", cur_st);

        if (area.height >= 4 and plot.bottom() < area.bottom()) {
            var foot = rows.rowRect(area, area.height - 1);
            if (plot.x > area.x) foot = rows.left(foot, "   └", axis, buf);
            foot = rows.rightFmt(foot, 4, "TPR {d:.2} FPR {d:.2}", .{ unit(sel_pt.tpr), unit(sel_pt.fpr) }, meta, buf);
            buf.fill(foot, "─", axis);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "roc curve computes auc, draws curve and moves threshold cursor" {
    var roc: RocCurve = .{
        .label = "fraud-v2",
        .selected = 2,
        .points = &.{
            .{ .fpr = 0.0, .tpr = 0.0, .threshold = 0.99 },
            .{ .fpr = 0.1, .tpr = 0.7, .threshold = 0.70 },
            .{ .fpr = 0.25, .tpr = 0.9, .threshold = 0.45 },
            .{ .fpr = 1.0, .tpr = 1.0, .threshold = 0.01 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 0.8675), roc.auc(), 0.001);
    try testing.expect(roc.handleKey(.{ .code = .left }));
    try testing.expectEqual(@as(usize, 1), roc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 6));
    defer buf.deinit();
    roc.render(buf.area, &buf);
    try expectRender(testing.allocator, 0, 0, roc, "");
    try expectRender(testing.allocator, 1, 1, RocCurve{}, "N");
}
