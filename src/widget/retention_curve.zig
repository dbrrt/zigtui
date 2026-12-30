//! `RetentionCurve`: Day-N survival percentage curves (`0%..100%`) comparing
//! onboarding or dining cohorts across elapsed retention periods.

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

pub const RetentionCohort = struct {
    name: []const u8,
    /// Retention percentages (`0..100`) from `D0` onward.
    pct: []const f64,
};

pub const RetentionCurve = struct {
    title: []const u8 = "Retention",
    cohorts: []const RetentionCohort = &.{},
    periods: []const []const u8 = &.{},
    selected_cohort: usize = 0,
    selected_period: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No cohorts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green).withBold(),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 100) else 0;
    }

    fn maxPeriods(self: RetentionCurve) usize {
        var m: usize = 0;
        for (self.cohorts) |c| m = @max(m, c.pct.len);
        return m;
    }

    fn cohortStyle(self: RetentionCurve, idx: usize) Style {
        return switch (idx % 3) {
            0 => self.primary_accent_style.over(self.style),
            1 => self.secondary_success_style.over(self.style),
            else => self.tertiary_warning_style.over(self.style),
        };
    }

    pub fn handleKey(self: *RetentionCurve, key: Key) bool {
        const cc = self.cohorts.len;
        const pc = self.maxPeriods();
        if (!self.focused or cc == 0 or pc == 0) return false;
        const cur_c = @min(self.selected_cohort, cc - 1);
        const cur_p = @min(self.selected_period, pc - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_period = cur_p -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_period = @min(cur_p + 1, pc - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_cohort = cur_c -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_cohort = @min(cur_c + 1, cc - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RetentionCurve, event: MouseEvent, area: Rect) bool {
        const cc = self.cohorts.len;
        const pc = self.maxPeriods();
        if (cc == 0 or pc == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        self.selected_period = @min((@as(usize, event.col - area.x) * pc) / @as(usize, area.width), pc - 1);
        return true;
    }

    pub fn render(self: RetentionCurve, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const cc = self.cohorts.len;
        const pc = self.maxPeriods();
        if (cc == 0 or pc == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sc = @min(self.selected_cohort, cc - 1);
        const cohort = self.cohorts[sc];
        const sp = if (cohort.pct.len > 0) @min(self.selected_period, cohort.pct.len - 1) else 0;
        const val = if (cohort.pct.len > 0) cleanPct(cohort.pct[sp]) else 0;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            var ptag_buf: [16]u8 = undefined;
            const ptag = if (sp < self.periods.len)
                self.periods[sp]
            else
                std.fmt.bufPrint(&ptag_buf, "P{d}", .{sp}) catch "P";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s}: {s}%",
                .{
                    cohort.name,
                    ptag,
                    format.compact(val, &vbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const x_hi: f64 = if (pc > 1) @floatFromInt(pc - 1) else 1.0;
        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, x_hi };
        dots.y_bounds = .{ 0, 102 };

        // 50% and 25% reference guide lines.
        dots.style = self.axis_style.over(self.style);
        dots.line(0, 50, x_hi, 50);
        dots.line(0, 25, x_hi, 25);

        // Cohort survival curves.
        for (self.cohorts, 0..) |coh, ci| {
            if (coh.pct.len == 0) continue;
            dots.style = self.cohortStyle(ci);
            var prev = cleanPct(coh.pct[0]);
            dots.point(0, prev);
            for (coh.pct[1..], 1..) |raw, pi| {
                const cur = cleanPct(raw);
                dots.line(@floatFromInt(pi - 1), prev, @floatFromInt(pi), cur);
                prev = cur;
            }
        }

        if (self.focused and cohort.pct.len > 0) {
            const nx = std.math.clamp(@as(f64, @floatFromInt(sp)) / x_hi, 0, 1);
            const ny = std.math.clamp(val / 102.0, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * @as(f64, @floatFromInt(plot.width - 1))));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "retention curve compares Day-N survival across cohorts" {
    var rc: RetentionCurve = .{
        .title = "Supper Club Retention",
        .periods = &.{ "D0", "D7", "D14", "D30", "D60" },
        .cohorts = &.{
            .{ .name = "Tasting", .pct = &.{ 100, 74, 62, 54, 49 } },
            .{ .name = "Walk-In", .pct = &.{ 100, 52, 38, 27, 22 } },
        },
    };
    try testing.expect(rc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), rc.selected_period);
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected_cohort);
    try testing.expect(rc.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    rc.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RetentionCurve{}, "N");
}
