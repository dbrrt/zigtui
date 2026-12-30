//! `CumulativeFlow`: stacked workflow-stage bands (`Done` at bottom through
//! `WIP` and `Ready`) revealing work-in-progress expansion across time steps.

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

pub const CfdStage = struct {
    name: []const u8,
    /// Cumulative or stage item counts at each time step (`>= 0`).
    counts: []const f64,
};

pub const CumulativeFlow = struct {
    title: []const u8 = "Cumulative Flow",
    /// Workflow stages ordered bottom-to-top (e.g. `Done`, `QA`, `In Progress`, `Ready`).
    stages: []const CfdStage = &.{},
    selected_stage: usize = 0,
    selected_step: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No flow data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    review_accent_style: Style = Style.default.withFg(.cyan),
    wip_warning_style: Style = Style.default.withFg(.yellow),
    queue_info_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const stage_glyphs = [_][]const u8{ "█", "▓", "▒", "░" };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    fn maxSteps(self: CumulativeFlow) usize {
        var m: usize = 0;
        for (self.stages) |st| m = @max(m, st.counts.len);
        return m;
    }

    fn countAt(self: CumulativeFlow, stage_idx: usize, step_idx: usize) f64 {
        if (stage_idx >= self.stages.len) return 0;
        const c = self.stages[stage_idx].counts;
        if (c.len == 0) return 0;
        if (step_idx >= c.len) return clean(c[c.len - 1]);
        return clean(c[step_idx]);
    }

    fn countInterp(self: CumulativeFlow, stage_idx: usize, t: f64) f64 {
        const idx0: usize = @intFromFloat(@floor(t));
        const frac = t - @floor(t);
        const v0 = self.countAt(stage_idx, idx0);
        const v1 = self.countAt(stage_idx, idx0 + 1);
        return v0 + (v1 - v0) * frac;
    }

    fn stageStyle(self: CumulativeFlow, idx: usize) Style {
        return switch (idx % 4) {
            0 => self.done_success_style.over(self.style),
            1 => self.review_accent_style.over(self.style),
            2 => self.wip_warning_style.over(self.style),
            else => self.queue_info_style.over(self.style),
        };
    }

    pub fn handleKey(self: *CumulativeFlow, key: Key) bool {
        const sc = self.stages.len;
        const tc = self.maxSteps();
        if (!self.focused or sc == 0 or tc == 0) return false;
        const cs = @min(self.selected_stage, sc - 1);
        const ct = @min(self.selected_step, tc - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_step = ct -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_step = @min(ct + 1, tc - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_stage = @min(cs + 1, sc - 1);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_stage = cs -| 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CumulativeFlow, event: MouseEvent, area: Rect) bool {
        const sc = self.stages.len;
        const tc = self.maxSteps();
        if (sc == 0 or tc == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (!event.isLeft(.press)) return false;
        const has_hdr = self.show_header and area.height > 1;
        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty() or !plot.contains(event.position())) return false;
        self.selected_step = @min((@as(usize, event.col - plot.x) * tc) / @as(usize, plot.width), tc - 1);
        const inv_y: usize = (plot.height - 1) - (event.row - plot.y);
        self.selected_stage = @min((inv_y * sc) / @as(usize, plot.height), sc - 1);
        return true;
    }

    pub fn render(self: CumulativeFlow, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const sc = self.stages.len;
        const tc = self.maxSteps();
        if (sc == 0 or tc == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_total: f64 = 1.0;
        for (0..tc) |ti| {
            var sum: f64 = 0;
            for (0..sc) |si| sum += self.countAt(si, ti);
            max_total = @max(max_total, sum);
        }

        const ss = @min(self.selected_stage, sc - 1);
        const st = @min(self.selected_step, tc - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} t{d}: {s}",
                .{
                    self.stages[ss].name,
                    st + 1,
                    format.compact(self.countAt(ss, st), &vbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const max_layers: usize = @min(sc, 16);
        const ph: f64 = @floatFromInt(plot.height);

        var cx: u16 = 0;
        while (cx < plot.width) : (cx += 1) {
            const t = if (plot.width <= 1 or tc <= 1)
                0.0
            else
                (@as(f64, @floatFromInt(cx)) / @as(f64, @floatFromInt(plot.width - 1))) * @as(f64, @floatFromInt(tc - 1));

            var cum_lo: f64 = 0;
            for (0..max_layers) |li| {
                const v = self.countInterp(li, t);
                const cum_hi = cum_lo + v;
                const r_top_f = (1.0 - std.math.clamp(cum_hi / max_total, 0, 1)) * ph;
                const r_bot_f = (1.0 - std.math.clamp(cum_lo / max_total, 0, 1)) * ph;
                const r0: u16 = @intFromFloat(@floor(std.math.clamp(r_top_f, 0, ph)));
                const r1: u16 = @intFromFloat(@ceil(std.math.clamp(r_bot_f, 0, ph)));
                const glyph = stage_glyphs[li % stage_glyphs.len];
                const st_style = self.stageStyle(li);
                var ry: u16 = r0;
                while (ry < r1 and ry < plot.height) : (ry += 1) {
                    _ = buf.setCell(plot.x + cx, plot.y + ry, glyph, st_style);
                }
                cum_lo = cum_hi;
            }
        }

        if (self.focused) {
            const cur_x: u16 = if (tc <= 1) 0 else @intCast((st * @as(usize, plot.width - 1)) / (tc - 1));
            var below: f64 = 0;
            for (0..@min(ss, max_layers)) |li| below += self.countAt(li, st);
            const mid_val = below + self.countAt(ss, st) * 0.5;
            const ny = std.math.clamp(mid_val / max_total, 0, 1);
            const cur_y: u16 = @intFromFloat(@round((1.0 - ny) * @as(f64, @floatFromInt(plot.height - 1))));
            _ = buf.setCell(plot.x + cur_x, plot.y + cur_y, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cumulative flow renders stacked stage bands and 2D cursor" {
    var cfd: CumulativeFlow = .{
        .title = "Ticket Flow",
        .stages = &.{
            .{ .name = "Served", .counts = &.{ 4, 12, 22, 34, 48 } },
            .{ .name = "Plating", .counts = &.{ 3, 5, 6, 5, 4 } },
            .{ .name = "Firing", .counts = &.{ 6, 9, 12, 10, 7 } },
            .{ .name = "Queued", .counts = &.{ 12, 14, 10, 6, 3 } },
        },
    };
    try testing.expect(cfd.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cfd.selected_step);
    try testing.expect(cfd.handleKey(.{ .code = .up }));
    try testing.expectEqual(@as(usize, 1), cfd.selected_stage);
    try testing.expect(cfd.handleMouse(.{ .col = 14, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    cfd.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, cfd, "");
    try expectRender(testing.allocator, 1, 1, CumulativeFlow{}, "N");
}
