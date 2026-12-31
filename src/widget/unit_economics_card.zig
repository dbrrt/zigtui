//! `UnitEconomicsCard`: FinOps efficiency card correlating cloud spend per `1k`
//! requests, per tenant, or per GB ingested with budget comparison and trends.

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

pub const CostTrendDir = enum {
    improving,
    flat,
    regressing,
};

pub const UnitCostMetricRow = struct {
    unit_label: []const u8,
    current_cost: []const u8,
    target_cost: []const u8,
    trend_delta: []const u8 = "-4%",
    spark: []const u8 = "▓▒░░",
    trend: CostTrendDir = .improving,
};

pub const UnitEconomicsCard = struct {
    card_title: []const u8 = "FinOps Unit Economics",
    monthly_run_rate: []const u8 = "$42.8k/mo",
    metrics: []const UnitCostMetricRow = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_targets: bool = true,
    show_sparklines: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unit-cost metrics configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    improving_success_style: Style = Style.default.withFg(.green).withBold(),
    flat_info_style: Style = Style.default.withFg(.cyan),
    regressing_danger_style: Style = Style.default.withFg(.red).withBold(),
    target_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn regressingCount(self: UnitEconomicsCard) usize {
        var count: usize = 0;
        for (self.metrics) |m| {
            if (m.trend == .regressing) count += 1;
        }
        return count;
    }

    pub fn takeDrill(self: *UnitEconomicsCard) ?usize {
        const d = self.drill_requested;
        self.drill_requested = null;
        return d;
    }

    pub fn handleKey(self: *UnitEconomicsCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_targets = !self.show_targets;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_sparklines = !self.show_sparklines;
            return true;
        }
        const n = self.metrics.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.drill_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *UnitEconomicsCard, event: MouseEvent, area: Rect) bool {
        const n = self.metrics.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.drill_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: UnitEconomicsCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.metrics.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const imp_st = self.improving_success_style.over(self.style);
        const flt_st = self.flat_info_style.over(self.style);
        const reg_st = self.regressing_danger_style.over(self.style);
        const tgt_st = self.target_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, " {s}", .{self.monthly_run_rate}, tgt_st, buf);
            rows.cut(hdr, self.card_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.metrics[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const t_st = switch (m.trend) {
                .improving => imp_st,
                .flat => flt_st,
                .regressing => reg_st,
            };
            const t_glyph = switch (m.trend) {
                .improving => "▼",
                .flat => "─",
                .regressing => "▲",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_sparklines) {
                rem = rows.rightFmt(rem, 6, " {s}", .{m.spark}, flt_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}{s}", .{ t_glyph, m.trend_delta }, t_st, buf);
            if (self.show_targets) {
                rem = rows.rightFmt(rem, 6, " /{s}", .{m.target_cost}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{m.current_cost}, t_st, buf);
            rows.cut(
                rem,
                m.unit_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "unit economics card counts regressing unit metrics and drills into cost breakdown" {
    var ue: UnitEconomicsCard = .{
        .metrics = &.{
            .{ .unit_label = "$ / 1k orders", .current_cost = "$0.14", .target_cost = "$0.16", .trend_delta = "-8%", .trend = .improving },
            .{ .unit_label = "$ / GB telemetry", .current_cost = "$0.62", .target_cost = "$0.45", .trend_delta = "+14%", .trend = .regressing },
        },
    };
    try testing.expectEqual(@as(usize, 1), ue.regressingCount());
    try testing.expect(ue.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ue.selected);
    try testing.expect(ue.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ue.takeDrill());
    try testing.expect(ue.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ue.show_targets);
    try testing.expect(ue.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ue.show_sparklines);
    try testing.expect(ue.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ue.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ue.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ue, "");
    try expectRender(testing.allocator, 1, 1, UnitEconomicsCard{}, "N");
}
