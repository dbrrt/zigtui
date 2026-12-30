//! `LeadTimeChart`: cycle-time scatter across delivered items overlaid with
//! `p50`, `p85`, and `p95` horizontal percentile SLA bands.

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

pub const LeadTimeItem = struct {
    label: []const u8 = "",
    day: f64,
    lead_time: f64,
};

pub const LeadTimeChart = struct {
    title: []const u8 = "Lead Time",
    items: []const LeadTimeItem = &.{},
    unit: []const u8 = "d",
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No items",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    outlier_danger_style: Style = Style.default.withFg(.red).withBold(),
    p50_success_style: Style = Style.default.withFg(.green),
    p85_warning_style: Style = Style.default.withFg(.yellow),
    p95_muted_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_sorted: usize = 128;

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v >= 0) @min(v, 1e9) else 0;
    }

    pub fn percentile(self: LeadTimeChart, q: f64) f64 {
        if (self.items.len == 0) return 0;
        var scratch: [max_sorted]f64 = undefined;
        const cnt = @min(self.items.len, max_sorted);
        for (0..cnt) |i| scratch[i] = clean(self.items[i].lead_time);
        std.mem.sort(f64, scratch[0..cnt], {}, std.sort.asc(f64));
        const clamped_q = std.math.clamp(q, 0, 1);
        const pos = clamped_q * @as(f64, @floatFromInt(cnt - 1));
        const idx0: usize = @intFromFloat(@floor(pos));
        const idx1 = @min(idx0 + 1, cnt - 1);
        const frac = pos - @floor(pos);
        return scratch[idx0] + (scratch[idx1] - scratch[idx0]) * frac;
    }

    pub fn handleKey(self: *LeadTimeChart, key: Key) bool {
        const n = self.items.len;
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

    pub fn handleMouse(self: *LeadTimeChart, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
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

    pub fn render(self: LeadTimeChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const p50 = self.percentile(0.50);
        const p85 = self.percentile(0.85);
        const p95 = self.percentile(0.95);

        var x_lo = clean(self.items[0].day);
        var x_hi = x_lo;
        var y_hi = @max(1.0, p95);
        for (self.items) |it| {
            const dx = clean(it.day);
            const lt = clean(it.lead_time);
            x_lo = @min(x_lo, dx);
            x_hi = @max(x_hi, dx);
            y_hi = @max(y_hi, lt);
        }
        if (x_hi - x_lo < 1e-6) x_hi = x_lo + 1.0;
        y_hi *= 1.08;

        const sel = @min(self.selected, n - 1);
        const si = self.items[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [20]u8 = undefined;
            var pbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}: {s}{s} p85={s}{s}",
                .{
                    if (si.label.len > 0) si.label else "item",
                    format.compact(clean(si.lead_time), &vbuf),
                    self.unit,
                    format.compact(p85, &pbuf),
                    self.unit,
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ x_lo, x_hi };
        dots.y_bounds = .{ 0, y_hi };

        // Percentile lines (`p50`, `p85`, `p95`).
        dots.style = self.p95_muted_style.over(self.style);
        dots.line(x_lo, p95, x_hi, p95);
        dots.style = self.p85_warning_style.over(self.style);
        dots.line(x_lo, p85, x_hi, p85);
        dots.style = self.p50_success_style.over(self.style);
        dots.line(x_lo, p50, x_hi, p50);

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Delivered item scatter (`•` <= p85, `▲` > p85 SLA outlier).
        for (self.items, 0..) |it, ii| {
            const lt = clean(it.lead_time);
            const nx = std.math.clamp((clean(it.day) - x_lo) / (x_hi - x_lo), 0, 1);
            const ny = std.math.clamp(lt / y_hi, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const is_sel = (ii == sel) and self.focused;
            const breach = lt > p85 + 1e-6;
            const glyph = if (is_sel) "◆" else if (breach) "▲" else "•";
            const st = if (is_sel)
                self.selected_style.over(self.style)
            else if (breach)
                self.outlier_danger_style.over(self.style)
            else
                self.normal_accent_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, glyph, st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lead time chart plots cycle-time scatter with p50/p85/p95 bands" {
    var ltc: LeadTimeChart = .{
        .title = "Ticket Turnaround",
        .unit = "m",
        .items = &.{
            .{ .label = "#101", .day = 1, .lead_time = 8 },
            .{ .label = "#102", .day = 2, .lead_time = 11 },
            .{ .label = "#103", .day = 3, .lead_time = 9 },
            .{ .label = "#104", .day = 4, .lead_time = 24 },
            .{ .label = "#105", .day = 5, .lead_time = 12 },
        },
    };
    try testing.expect(ltc.percentile(0.85) >= ltc.percentile(0.50));
    try testing.expect(ltc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), ltc.selected);
    try testing.expect(ltc.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 7));
    defer buf.deinit();
    ltc.render(.init(0, 0, 38, 7), &buf);
    try expectRender(testing.allocator, 0, 0, ltc, "");
    try expectRender(testing.allocator, 1, 1, LeadTimeChart{}, "N");
}
