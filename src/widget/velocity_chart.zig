//! `VelocityChart`: iteration planned vs completed vertical bars overlaid with
//! a rolling 3-sprint average velocity line.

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

pub const VelocitySprint = struct {
    label: []const u8 = "",
    planned: f64,
    completed: f64,
};

pub const VelocityChart = struct {
    title: []const u8 = "Velocity",
    sprints: []const VelocitySprint = &.{},
    rolling_window: usize = 3,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No sprints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    planned_muted_style: Style = Style.default.withFg(.blue),
    completed_success_style: Style = Style.default.withFg(.green).withBold(),
    average_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    pub fn rollingAverage(self: VelocityChart, idx: usize) f64 {
        if (self.sprints.len == 0) return 0;
        const hi = @min(idx, self.sprints.len - 1);
        const win = @max(@as(usize, 1), self.rolling_window);
        const lo = (hi + 1) -| win;
        var sum: f64 = 0;
        var cnt: usize = 0;
        for (lo..hi + 1) |si| {
            sum += clean(self.sprints[si].completed);
            cnt += 1;
        }
        return sum / @as(f64, @floatFromInt(cnt));
    }

    pub fn handleKey(self: *VelocityChart, key: Key) bool {
        const n = self.sprints.len;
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

    pub fn handleMouse(self: *VelocityChart, event: MouseEvent, area: Rect) bool {
        const n = self.sprints.len;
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

    pub fn render(self: VelocityChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.sprints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var y_hi: f64 = 1.0;
        for (self.sprints) |sp| {
            y_hi = @max(y_hi, @max(clean(sp.planned), clean(sp.completed)));
        }

        const sel = @min(self.selected, n - 1);
        const ss = self.sprints[sel];
        const avg = self.rollingAverage(sel);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var cbuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var abuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}: {s}/{s} avg={s}",
                .{
                    if (ss.label.len > 0) ss.label else "S",
                    format.compact(clean(ss.completed), &cbuf),
                    format.compact(clean(ss.planned), &pbuf),
                    format.compact(avg, &abuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_footer = body.height >= 3;
        const bars_h: u16 = if (has_footer) body.height - 1 else body.height;
        const bars_rect: Rect = .init(body.x, body.y, body.width, bars_h);

        const slot_w = @max(@as(usize, 1), @as(usize, bars_rect.width) / n);
        const plan_st = self.planned_muted_style.over(self.style);
        const done_st = self.completed_success_style.over(self.style);
        const avg_st = self.average_warning_style.over(self.style);

        for (self.sprints, 0..) |sp, si| {
            const x0_usz = si * slot_w;
            if (x0_usz >= bars_rect.width) break;
            const col_x = bars_rect.x + @as(u16, @intCast(x0_usz));
            const avail: u16 = @intCast(@min(slot_w, @as(usize, bars_rect.width) - x0_usz));
            const bar_pair_w: u16 = if (avail >= 3) avail - 1 else avail;
            const plan_w: u16 = @max(@as(u16, 1), bar_pair_w / 2);
            const done_w: u16 = if (bar_pair_w > plan_w) bar_pair_w - plan_w else 1;
            const done_off: u16 = if (bar_pair_w > plan_w) plan_w else 0;

            const p_rows: u16 = @intFromFloat(@round(std.math.clamp(clean(sp.planned) / y_hi, 0, 1) * @as(f64, @floatFromInt(bars_h))));
            const c_rows: u16 = @intFromFloat(@round(std.math.clamp(clean(sp.completed) / y_hi, 0, 1) * @as(f64, @floatFromInt(bars_h))));

            var r: u16 = 0;
            while (r < p_rows and r < bars_h) : (r += 1) {
                var dx: u16 = 0;
                while (dx < plan_w and col_x + dx < bars_rect.x + bars_rect.width) : (dx += 1) {
                    _ = buf.setCell(col_x + dx, bars_rect.y + bars_h - 1 - r, "▒", plan_st);
                }
            }

            r = 0;
            while (r < c_rows and r < bars_h) : (r += 1) {
                var dx: u16 = 0;
                while (dx < done_w and col_x + done_off + dx < bars_rect.x + bars_rect.width) : (dx += 1) {
                    _ = buf.setCell(col_x + done_off + dx, bars_rect.y + bars_h - 1 - r, "█", done_st);
                }
            }

            // Rolling average marker (`●`, or `◆` when selected & focused).
            const r_avg = self.rollingAverage(si);
            const avg_ny = std.math.clamp(r_avg / y_hi, 0, 1);
            const avg_y: u16 = @intFromFloat(@round((1.0 - avg_ny) * @as(f64, @floatFromInt(bars_h - 1))));
            const is_sel = (si == sel) and self.focused;
            const mark_x = @min(col_x + done_off, bars_rect.x + bars_rect.width - 1);
            _ = buf.setCell(
                mark_x,
                bars_rect.y + avg_y,
                if (is_sel) "◆" else "●",
                if (is_sel) self.selected_style.over(self.style) else avg_st,
            );

            if (has_footer and sp.label.len > 0) {
                const lbl_st = if (si == sel and self.focused)
                    self.selected_style.over(self.style)
                else
                    self.label_style.over(self.style);
                rows.cut(.init(col_x, body.y + bars_h, avail, 1), sp.label, lbl_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "velocity chart renders planned/completed bars and rolling average" {
    var vc: VelocityChart = .{
        .title = "Kitchen Sprint Velocity",
        .sprints = &.{
            .{ .label = "S1", .planned = 28, .completed = 24 },
            .{ .label = "S2", .planned = 30, .completed = 29 },
            .{ .label = "S3", .planned = 32, .completed = 34 },
            .{ .label = "S4", .planned = 34, .completed = 33 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 32.0), vc.rollingAverage(3), 1e-6);
    try testing.expect(vc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), vc.selected);
    try testing.expect(vc.handleMouse(.{ .col = 22, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    vc.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, vc, "");
    try expectRender(testing.allocator, 1, 1, VelocityChart{}, "N");
}
