//! `CalibrationCurve`: predicted probability bins vs observed empirical
//! frequency plotted against the ideal `y = x` diagonal with Brier readout.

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

pub const CalibrationBin = struct {
    predicted: f64,
    observed: f64,
    count: u32 = 1,
};

pub const CalibrationCurve = struct {
    title: []const u8 = "Calibration",
    bins: []const CalibrationBin = &.{},
    /// Optional explicit Brier score; if `null`, weighted bin MSE is displayed.
    brier_score: ?f64 = null,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No bins",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    over_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    under_info_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanProb(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    pub fn computedBrier(self: CalibrationCurve) f64 {
        if (self.brier_score) |b| return cleanProb(b);
        if (self.bins.len == 0) return 0;
        var num: f64 = 0;
        var den: f64 = 0;
        for (self.bins) |b| {
            const w: f64 = @floatFromInt(@max(b.count, 1));
            const d = cleanProb(b.predicted) - cleanProb(b.observed);
            num += w * d * d;
            den += w;
        }
        return if (den > 0) num / den else 0;
    }

    pub fn handleKey(self: *CalibrationCurve, key: Key) bool {
        const n = self.bins.len;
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

    pub fn handleMouse(self: *CalibrationCurve, event: MouseEvent, area: Rect) bool {
        const n = self.bins.len;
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

    pub fn render(self: CalibrationCurve, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.bins.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.bins.len - 1);
        const sb = self.bins[sel];
        const brier = self.computedBrier();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var bbuf: [24]u8 = undefined;
            var pbuf: [24]u8 = undefined;
            var obuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "Brier={s} p={s} obs={s}",
                .{
                    format.compact(brier, &bbuf),
                    format.compact(cleanProb(sb.predicted), &pbuf),
                    format.compact(cleanProb(sb.observed), &obuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, 1 };
        dots.y_bounds = .{ 0, 1 };
        dots.style = self.axis_style.over(self.style);
        dots.line(0, 0, 1, 1);

        dots.style = self.curve_accent_style.over(self.style);
        var prev = self.bins[0];
        for (self.bins[1..]) |cur| {
            dots.line(
                cleanProb(prev.predicted),
                cleanProb(prev.observed),
                cleanProb(cur.predicted),
                cleanProb(cur.observed),
            );
            prev = cur;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);
        for (self.bins, 0..) |b, i| {
            const px = cleanProb(b.predicted);
            const py = cleanProb(b.observed);
            const cx: u16 = @intFromFloat(@round(px * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - py) * h_max));
            const is_sel = self.focused and i == sel;
            const gap = px - py;
            const st = if (is_sel)
                self.selected_style.over(self.style)
            else if (gap > 0.06)
                self.over_warning_style.over(self.style)
            else if (gap < -0.06)
                self.under_info_style.over(self.style)
            else
                self.curve_accent_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, if (is_sel) "◆" else "●", st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "calibration curve plots reliability bins against ideal diagonal" {
    var cc: CalibrationCurve = .{
        .title = "No-Show Risk",
        .bins = &.{
            .{ .predicted = 0.1, .observed = 0.09, .count = 50 },
            .{ .predicted = 0.3, .observed = 0.27, .count = 40 },
            .{ .predicted = 0.5, .observed = 0.52, .count = 35 },
            .{ .predicted = 0.7, .observed = 0.62, .count = 30 },
            .{ .predicted = 0.9, .observed = 0.88, .count = 20 },
        },
    };
    try testing.expect(cc.computedBrier() < 0.01);
    try testing.expect(cc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cc.selected);
    try testing.expect(cc.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 32, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 7));
    defer buf.deinit();
    cc.render(.init(0, 0, 32, 7), &buf);
    try expectRender(testing.allocator, 0, 0, cc, "");
    try expectRender(testing.allocator, 1, 1, CalibrationCurve{}, "N");
}
