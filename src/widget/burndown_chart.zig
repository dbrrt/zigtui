//! `BurndownChart`: remaining effort curve plotted against an ideal linear
//! glidepath with `▲`/`▼` scope-change markers.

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

pub const BurndownStep = struct {
    label: []const u8 = "",
    remaining: f64,
    /// Scope added (`> 0`) or removed (`< 0`) during this period.
    scope_delta: f64 = 0,
};

pub const BurndownChart = struct {
    title: []const u8 = "Burndown",
    steps: []const BurndownStep = &.{},
    /// Total periods in the iteration (`0` uses `steps.len - 1`).
    total_steps: usize = 0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No burndown",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    remaining_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ideal_muted_style: Style = Style.default.withDim(),
    creep_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cut_success_style: Style = Style.default.withFg(.green).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPos(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    fn cleanDelta(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    pub fn handleKey(self: *BurndownChart, key: Key) bool {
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

    pub fn handleMouse(self: *BurndownChart, event: MouseEvent, area: Rect) bool {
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

    pub fn render(self: BurndownChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.steps.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const start_rem = cleanPos(self.steps[0].remaining);
        var y_hi = @max(1.0, start_rem);
        for (self.steps) |st| {
            y_hi = @max(y_hi, cleanPos(st.remaining));
        }
        y_hi *= 1.06;

        const span_steps = @max(if (n > 1) n - 1 else 1, self.total_steps);
        const x_hi: f64 = @floatFromInt(span_steps);

        const sel = @min(self.selected, n - 1);
        const ss = self.steps[sel];
        const ideal_at_sel = start_rem * (1.0 - @min(1.0, @as(f64, @floatFromInt(sel)) / x_hi));

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [20]u8 = undefined;
            var ibuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}: {s}pts (id {s})",
                .{
                    if (ss.label.len > 0) ss.label else "D",
                    format.compact(cleanPos(ss.remaining), &rbuf),
                    format.compact(ideal_at_sel, &ibuf),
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

        // Ideal linear glidepath from initial effort down to zero.
        dots.style = self.ideal_muted_style.over(self.style);
        dots.line(0, start_rem, x_hi, 0);

        // Actual remaining effort curve.
        dots.style = self.remaining_accent_style.over(self.style);
        var prev_r = start_rem;
        dots.point(0, prev_r);
        for (self.steps[1..], 1..) |st, si| {
            const cur_r = cleanPos(st.remaining);
            dots.line(@floatFromInt(si - 1), prev_r, @floatFromInt(si), cur_r);
            prev_r = cur_r;
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Scope-change markers (`▲` scope creep, `▼` scope cut).
        for (self.steps, 0..) |st, si| {
            const d = cleanDelta(st.scope_delta);
            if (@abs(d) < 1e-6) continue;
            const nx = std.math.clamp(@as(f64, @floatFromInt(si)) / x_hi, 0, 1);
            const ny = std.math.clamp(cleanPos(st.remaining) / y_hi, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const glyph = if (d > 0) "▲" else "▼";
            const gst = if (d > 0) self.creep_warning_style.over(self.style) else self.cut_success_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, glyph, gst);
        }

        if (self.focused) {
            const nx = std.math.clamp(@as(f64, @floatFromInt(sel)) / x_hi, 0, 1);
            const ny = std.math.clamp(cleanPos(ss.remaining) / y_hi, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "burndown chart plots remaining effort against ideal glidepath" {
    var bd: BurndownChart = .{
        .title = "Prep Sprint 12",
        .total_steps = 6,
        .steps = &.{
            .{ .label = "D1", .remaining = 48 },
            .{ .label = "D2", .remaining = 40 },
            .{ .label = "D3", .remaining = 38, .scope_delta = 6 },
            .{ .label = "D4", .remaining = 26 },
            .{ .label = "D5", .remaining = 14, .scope_delta = -3 },
        },
    };
    try testing.expect(bd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), bd.selected);
    try testing.expect(bd.handleMouse(.{ .col = 18, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    bd.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, bd, "");
    try expectRender(testing.allocator, 1, 1, BurndownChart{}, "N");
}
