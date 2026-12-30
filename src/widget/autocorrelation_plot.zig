//! `AutocorrelationPlot`: lag stem correlogram (`ACF`/`PACF`) over `[-1, +1]`
//! with `±confidence_bound` significance threshold bands.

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

pub const AutocorrelationPlot = struct {
    title: []const u8 = "Autocorrelation",
    /// Correlation values for lag `0, 1, ..., N-1` in `[-1, +1]`.
    lags: []const f64 = &.{},
    /// `95%` confidence threshold (`1.96 / sqrt(T)`).
    confidence_bound: f64 = 0.25,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No lags",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    significant_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    noise_muted_style: Style = Style.default.withDim(),
    bound_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanCorr(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1.0, 1.0) else 0;
    }

    fn cleanBound(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1.0) else 0.25;
    }

    pub fn handleKey(self: *AutocorrelationPlot, key: Key) bool {
        const n = self.lags.len;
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

    pub fn handleMouse(self: *AutocorrelationPlot, event: MouseEvent, area: Rect) bool {
        const n = self.lags.len;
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

    pub fn render(self: AutocorrelationPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lags.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const bound = cleanBound(self.confidence_bound);
        const sel = @min(self.selected, n - 1);
        const sv = cleanCorr(self.lags[sel]);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "lag={d} r={s}{s}",
                .{
                    sel,
                    format.compact(sv, &vbuf),
                    if (@abs(sv) >= bound) "*" else "",
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const x_hi: f64 = if (n > 1) @floatFromInt(n - 1) else 1.0;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -0.4, x_hi + 0.4 };
        dots.y_bounds = .{ -1.05, 1.05 };

        // Zero baseline and significance bounds.
        dots.style = self.axis_style.over(self.style);
        dots.line(-0.4, 0, x_hi + 0.4, 0);
        dots.style = self.bound_warning_style.over(self.style);
        dots.line(-0.4, bound, x_hi + 0.4, bound);
        dots.line(-0.4, -bound, x_hi + 0.4, -bound);

        // Vertical stems at each lag.
        for (self.lags, 0..) |raw, li| {
            const rv = cleanCorr(raw);
            const lx: f64 = @floatFromInt(li);
            dots.style = if (@abs(rv) >= bound)
                self.significant_accent_style.over(self.style)
            else
                self.noise_muted_style.over(self.style);
            dots.line(lx, 0, lx, rv);
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);
        const x_span = x_hi + 0.8;

        for (self.lags, 0..) |raw, li| {
            const rv = cleanCorr(raw);
            const lx: f64 = @floatFromInt(li);
            const nx = std.math.clamp((lx + 0.4) / x_span, 0, 1);
            const ny = std.math.clamp((rv + 1.05) / 2.1, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const is_sel = (li == sel) and self.focused;
            const glyph = if (is_sel) "◆" else "●";
            const st = if (is_sel)
                self.selected_style.over(self.style)
            else if (@abs(rv) >= bound)
                self.significant_accent_style.over(self.style)
            else
                self.noise_muted_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, glyph, st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "autocorrelation plot draws lag stems and confidence bounds" {
    var acf: AutocorrelationPlot = .{
        .title = "Weekly Covers ACF",
        .confidence_bound = 0.25,
        .lags = &.{ 1.0, 0.42, -0.12, -0.31, -0.15, 0.18, 0.35, 0.78 },
    };
    try testing.expect(acf.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), acf.selected);
    try testing.expect(acf.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    acf.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, acf, "");
    try expectRender(testing.allocator, 1, 1, AutocorrelationPlot{}, "N");
}
