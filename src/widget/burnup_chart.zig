//! `BurnupChart`: completed work and total scope lines converging toward a
//! projected milestone completion step.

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

pub const BurnupStep = struct {
    label: []const u8 = "",
    completed: f64,
    scope: f64,
};

pub const BurnupChart = struct {
    title: []const u8 = "Burnup",
    steps: []const BurnupStep = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No sprints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    scope_warning_style: Style = Style.default.withFg(.yellow),
    forecast_info_style: Style = Style.default.withFg(.cyan),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    /// Projected zero-indexed period where linear velocity crosses latest scope.
    pub fn forecastStep(self: BurnupChart) ?f64 {
        const n = self.steps.len;
        if (n < 2) return null;
        const first_c = clean(self.steps[0].completed);
        const last_c = clean(self.steps[n - 1].completed);
        const last_s = clean(self.steps[n - 1].scope);
        const last_x: f64 = @floatFromInt(n - 1);
        if (last_c >= last_s) return last_x;
        const vel = (last_c - first_c) / last_x;
        if (vel <= 1e-6) return null;
        const extra = (last_s - last_c) / vel;
        return @min(last_x + extra, last_x * 4.0 + 4.0);
    }

    pub fn handleKey(self: *BurnupChart, key: Key) bool {
        const n = self.steps.len;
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

    pub fn handleMouse(self: *BurnupChart, event: MouseEvent, area: Rect) bool {
        const n = self.steps.len;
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

    pub fn render(self: BurnupChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.steps.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var y_hi: f64 = 1.0;
        for (self.steps) |st| {
            y_hi = @max(y_hi, @max(clean(st.completed), clean(st.scope)));
        }
        y_hi *= 1.06;

        const last_x: f64 = if (n > 1) @floatFromInt(n - 1) else 1.0;
        const forecast = self.forecastStep();
        const x_hi = if (forecast) |fx| @max(last_x, fx) else last_x;

        const sel = @min(self.selected, n - 1);
        const ss = self.steps[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var cbuf: [20]u8 = undefined;
            var sbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}: {s}/{s}",
                .{
                    if (ss.label.len > 0) ss.label else "S",
                    format.compact(clean(ss.completed), &cbuf),
                    format.compact(clean(ss.scope), &sbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, x_hi };
        dots.y_bounds = .{ 0, y_hi };

        // Baseline.
        dots.style = self.axis_style.over(self.style);
        dots.line(0, 0, x_hi, 0);

        // Total scope ceiling line (extended horizontally to forecast).
        dots.style = self.scope_warning_style.over(self.style);
        var prev_s = clean(self.steps[0].scope);
        dots.point(0, prev_s);
        for (self.steps[1..], 1..) |st, si| {
            const cur_s = clean(st.scope);
            dots.line(@floatFromInt(si - 1), prev_s, @floatFromInt(si), cur_s);
            prev_s = cur_s;
        }
        if (x_hi > last_x) {
            dots.line(last_x, prev_s, x_hi, prev_s);
        }

        // Forecast projection ray.
        if (forecast) |fx| {
            if (fx > last_x) {
                dots.style = self.forecast_info_style.over(self.style);
                dots.line(last_x, clean(self.steps[n - 1].completed), fx, prev_s);
            }
        }

        // Completed work curve.
        dots.style = self.done_success_style.over(self.style);
        var prev_c = clean(self.steps[0].completed);
        dots.point(0, prev_c);
        for (self.steps[1..], 1..) |st, si| {
            const cur_c = clean(st.completed);
            dots.line(@floatFromInt(si - 1), prev_c, @floatFromInt(si), cur_c);
            prev_c = cur_c;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        if (forecast) |fx| {
            const fnx = std.math.clamp(fx / x_hi, 0, 1);
            const fny = std.math.clamp(prev_s / y_hi, 0, 1);
            const fcx: u16 = @intFromFloat(@round(fnx * w_max));
            const fcy: u16 = @intFromFloat(@round((1.0 - fny) * h_max));
            _ = buf.setCell(plot.x + fcx, plot.y + fcy, "✕", self.forecast_info_style.over(self.style));
        }

        if (self.focused) {
            const sx: f64 = @floatFromInt(sel);
            const nx = std.math.clamp(sx / x_hi, 0, 1);
            const ny = std.math.clamp(clean(ss.completed) / y_hi, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "burnup chart plots completed and scope lines with milestone forecast" {
    var bu: BurnupChart = .{
        .title = "Autumn Menu Launch",
        .steps = &.{
            .{ .label = "W1", .completed = 8, .scope = 42 },
            .{ .label = "W2", .completed = 17, .scope = 44 },
            .{ .label = "W3", .completed = 27, .scope = 48 },
            .{ .label = "W4", .completed = 36, .scope = 48 },
        },
    };
    try testing.expect(bu.forecastStep() != null);
    try testing.expect(bu.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), bu.selected);
    try testing.expect(bu.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    bu.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, bu, "");
    try expectRender(testing.allocator, 1, 1, BurnupChart{}, "N");
}
