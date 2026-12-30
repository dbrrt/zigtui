//! `EyeDiagram`: overlaid 2-UI high-speed symbol transition traces revealing
//! vertical eye opening (noise margin) and timing crossing jitter.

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

pub const EyeDiagram = struct {
    title: []const u8 = "Eye Diagram",
    /// Symbol-synchronized voltage sweeps across `[0, 2 UI]`.
    traces: []const []const f64 = &.{},
    decision_threshold: f64 = 0,
    selected_trace: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No traces",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    trace_muted_style: Style = Style.default.withFg(.blue),
    focus_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    eye_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    /// Vertical eye opening (`min_high - max_low`) at the `1.0 UI` center sample.
    pub fn eyeOpening(self: EyeDiagram) f64 {
        const thresh = clean(self.decision_threshold);
        var min_high: f64 = std.math.inf(f64);
        var max_low: f64 = -std.math.inf(f64);
        var has_high = false;
        var has_low = false;
        for (self.traces) |tr| {
            if (tr.len == 0) continue;
            const mid = clean(tr[tr.len / 2]);
            if (mid >= thresh) {
                min_high = @min(min_high, mid);
                has_high = true;
            } else {
                max_low = @max(max_low, mid);
                has_low = true;
            }
        }
        if (!has_high or !has_low) return 0;
        return @max(0, min_high - max_low);
    }

    pub fn handleKey(self: *EyeDiagram, key: Key) bool {
        const n = self.traces.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected_trace, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected_trace = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected_trace = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EyeDiagram, event: MouseEvent, area: Rect) bool {
        const n = self.traces.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected_trace, n - 1);
        if (event.action == .scroll_up) {
            self.selected_trace = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_trace = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected_trace = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: EyeDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var valid_traces: usize = 0;
        for (self.traces) |tr| {
            if (tr.len > 0) valid_traces += 1;
        }
        if (valid_traces == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const thresh = clean(self.decision_threshold);
        var v_lo = thresh;
        var v_hi = thresh;
        for (self.traces) |tr| {
            for (tr) |raw| {
                const v = clean(raw);
                v_lo = @min(v_lo, v);
                v_hi = @max(v_hi, v);
            }
        }
        const pad = @max(0.1, (v_hi - v_lo) * 0.1);
        v_lo -= pad;
        v_hi += pad;

        const sel = @min(self.selected_trace, self.traces.len - 1);
        const opening = self.eyeOpening();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var obuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "#{d}/{d} eye={s}V",
                .{
                    sel + 1,
                    self.traces.len,
                    format.compact(opening, &obuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0.0, 2.0 };
        dots.y_bounds = .{ v_lo, v_hi };

        // Decision threshold (horizontal) and 0.5/1.0/1.5 UI sampling gridlines.
        dots.style = self.axis_style.over(self.style);
        dots.line(0, thresh, 2.0, thresh);
        dots.line(1.0, v_lo, 1.0, v_hi);

        // Background persistence traces.
        dots.style = self.trace_muted_style.over(self.style);
        for (self.traces, 0..) |tr, ti| {
            if (ti == sel or tr.len == 0) continue;
            if (tr.len == 1) {
                dots.point(1.0, clean(tr[0]));
                continue;
            }
            const denom: f64 = @floatFromInt(tr.len - 1);
            var prev_v = clean(tr[0]);
            for (tr[1..], 1..) |raw, si| {
                const x0 = (@as(f64, @floatFromInt(si - 1)) / denom) * 2.0;
                const x1 = (@as(f64, @floatFromInt(si)) / denom) * 2.0;
                const cur_v = clean(raw);
                dots.line(x0, prev_v, x1, cur_v);
                prev_v = cur_v;
            }
        }

        // Selected trace highlighted on top.
        const str = self.traces[sel];
        if (str.len > 0) {
            dots.style = self.focus_accent_style.over(self.style);
            if (str.len == 1) {
                dots.point(1.0, clean(str[0]));
            } else {
                const denom: f64 = @floatFromInt(str.len - 1);
                var prev_v = clean(str[0]);
                for (str[1..], 1..) |raw, si| {
                    const x0 = (@as(f64, @floatFromInt(si - 1)) / denom) * 2.0;
                    const x1 = (@as(f64, @floatFromInt(si)) / denom) * 2.0;
                    const cur_v = clean(raw);
                    dots.line(x0, prev_v, x1, cur_v);
                    prev_v = cur_v;
                }
            }
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Eye center sampling crosshair (`1.0 UI, thresh`).
        const th_ny = std.math.clamp((thresh - v_lo) / (v_hi - v_lo), 0, 1);
        const eye_cx: u16 = @intFromFloat(@round(0.5 * w_max));
        const eye_cy: u16 = @intFromFloat(@round((1.0 - th_ny) * h_max));
        _ = buf.setCell(plot.x + eye_cx, plot.y + eye_cy, "+", self.eye_success_style.over(self.style));

        // Selected trace sampling-instant cursor (`1.0 UI`).
        if (self.focused and str.len > 0) {
            const sample_v = clean(str[str.len / 2]);
            const ny = std.math.clamp((sample_v - v_lo) / (v_hi - v_lo), 0, 1);
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + eye_cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "eye diagram overlays symbol sweeps and measures eye opening" {
    var ed: EyeDiagram = .{
        .title = "CAN-Bus Eye",
        .traces = &.{
            &.{ -0.9, -0.4, 0.5, 0.92, 0.95, 0.4, -0.5, -0.9 },
            &.{ 0.9, 0.5, -0.4, -0.88, -0.92, -0.3, 0.6, 0.9 },
            &.{ -0.85, 0.2, 0.86, 0.90, 0.88, 0.85, 0.2, -0.85 },
            &.{ 0.85, -0.2, -0.84, -0.86, -0.85, -0.82, -0.2, 0.85 },
        },
    };
    try testing.expect(ed.eyeOpening() > 1.5);
    try testing.expect(ed.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), ed.selected_trace);
    try testing.expect(ed.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    ed.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, ed, "");
    try expectRender(testing.allocator, 1, 1, EyeDiagram{}, "N");
}
