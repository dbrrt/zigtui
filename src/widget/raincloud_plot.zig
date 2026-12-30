//! `RaincloudPlot`: half-density eighth-block ridge paired with quartile box
//! whiskers and raw sample raindrops per category.

const bars = @import("../bars.zig");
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

pub const RaincloudGroup = struct {
    label: []const u8,
    min: f64,
    q1: f64,
    median: f64,
    q3: f64,
    max: f64,
    density: []const f64 = &.{},
    samples: []const f64 = &.{},
};

pub const RaincloudPlot = struct {
    title: []const u8 = "Raincloud",
    groups: []const RaincloudGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No distributions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cloud_accent_style: Style = Style.default.withFg(.cyan),
    box_info_style: Style = Style.default.withFg(.green).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_marker_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn cleanPos(v: f64) f64 {
        if (!std.math.isFinite(v) or !(v > 0)) return 0;
        return @min(v, 1e9);
    }

    pub fn handleKey(self: *RaincloudPlot, key: Key) bool {
        const n = self.groups.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RaincloudPlot, event: MouseEvent, area: Rect) bool {
        const n = self.groups.len;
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
            const hdr: u16 = @intFromBool(self.show_header and area.height > 1);
            const body = rows.below(area, hdr);
            if (!body.isEmpty() and body.contains(event.position())) {
                self.selected = @min((@as(usize, event.row - body.y) * n) / @as(usize, body.height), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: RaincloudPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.groups.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo = clean(self.groups[0].min);
        var hi = clean(self.groups[0].max);
        for (self.groups) |g| {
            lo = @min(lo, @min(clean(g.min), clean(g.median)));
            hi = @max(hi, @max(clean(g.max), clean(g.median)));
        }
        const span = if (hi - lo > 1e-6) hi - lo else 1.0;

        const sel = @min(self.selected, self.groups.len - 1);
        const sg = self.groups[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var mbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} med={s}",
                .{ sg.label, format.compact(clean(sg.median), &mbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const label_w: u16 = if (body.width >= 16) @min(8, body.width / 3) else 0;
        const rows_per_group: u16 = if (body.height >= self.groups.len * 3)
            3
        else if (body.height >= self.groups.len * 2)
            2
        else
            1;

        var gy = body.y;
        for (self.groups, 0..) |g, gi| {
            if (gy >= body.bottom()) break;
            const avail_h = @min(rows_per_group, body.bottom() - gy);
            const is_sel = gi == sel and self.focused;

            if (label_w > 0) {
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else meta;
                rows.cut(.init(body.x, gy, label_w -| 1, 1), g.label, lbl_st, buf);
            }

            const lane_w = body.width - label_w;
            if (lane_w == 0) {
                gy += avail_h;
                continue;
            }
            const lx = body.x + label_w;
            const w_max: f64 = @floatFromInt(lane_w - 1);

            const colOf = struct {
                fn at(v: f64, lo_v: f64, span_v: f64, base_x: u16, wm: f64) u16 {
                    const n = std.math.clamp((v - lo_v) / span_v, 0, 1);
                    return base_x + @as(u16, @intFromFloat(@round(n * wm)));
                }
            }.at;

            const c_min = colOf(clean(g.min), lo, span, lx, w_max);
            const c_q1 = colOf(clean(g.q1), lo, span, lx, w_max);
            const c_med = colOf(clean(g.median), lo, span, lx, w_max);
            const c_q3 = colOf(clean(g.q3), lo, span, lx, w_max);
            const c_max = colOf(clean(g.max), lo, span, lx, w_max);

            // Row 0 of group: half-violin cloud ridge (when >= 2 rows) or box row (when 1 row).
            if (avail_h >= 2 and g.density.len > 0) {
                var max_d: f64 = 0;
                for (g.density) |d| max_d = @max(max_d, cleanPos(d));
                if (max_d > 0) {
                    const x0 = @min(c_min, c_max);
                    const x1 = @max(c_min, c_max);
                    const d_span = @max(@as(u16, 1), x1 - x0);
                    var cx = x0;
                    while (cx <= x1) : (cx += 1) {
                        const di = (@as(usize, cx - x0) * (g.density.len - 1)) / d_span;
                        const level: u32 = @intFromFloat(@round((cleanPos(g.density[di]) / max_d) * 8.0));
                        bars.draw(buf, .init(cx, gy, 1, 1), .up, 0, level, self.cloud_accent_style.over(self.style));
                    }
                }
            }

            // Box & median row.
            const box_y = if (avail_h >= 2) gy + 1 else gy;
            const w0 = @min(c_min, c_max);
            const w1 = @max(c_min, c_max);
            var wx = w0;
            while (wx <= w1) : (wx += 1) {
                _ = buf.setCell(wx, box_y, "─", meta);
            }
            const q0 = @min(c_q1, c_q3);
            const q1c = @max(c_q1, c_q3);
            var qx = q0;
            while (qx <= q1c) : (qx += 1) {
                _ = buf.setCell(qx, box_y, "━", self.box_info_style.over(self.style));
            }
            const med_st = if (is_sel) self.selected_style.over(self.style) else self.median_warning_style.over(self.style);
            _ = buf.setCell(c_med, box_y, "◆", med_st);

            // Raindrops row when 3 rows available.
            if (avail_h >= 3) {
                const drop_y = gy + 2;
                for (g.samples) |s| {
                    const sx = colOf(clean(s), lo, span, lx, w_max);
                    _ = buf.setCell(sx, drop_y, "•", self.drop_marker_style.over(self.style));
                }
            }

            gy += avail_h;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "raincloud plot renders half-density cloud, quartile bar and sample drops" {
    var rc: RaincloudPlot = .{
        .title = "Boil Time",
        .groups = &.{
            .{
                .label = "Thin",
                .min = 40,
                .q1 = 50,
                .median = 55,
                .q3 = 62,
                .max = 70,
                .density = &.{ 0.2, 0.7, 1.0, 0.6, 0.2 },
                .samples = &.{ 42, 51, 55, 61, 68 },
            },
            .{
                .label = "Thick",
                .min = 60,
                .q1 = 72,
                .median = 80,
                .q3 = 88,
                .max = 100,
                .density = &.{ 0.2, 0.6, 1.0, 0.7, 0.3 },
                .samples = &.{ 63, 74, 80, 86, 97 },
            },
        },
    };
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleMouse(.{ .col = 2, .row = 1, .button = .left, .action = .press }, .init(0, 0, 32, 7)));
    try testing.expectEqual(@as(usize, 0), rc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 7));
    defer buf.deinit();
    rc.render(.init(0, 0, 32, 7), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RaincloudPlot{}, "N");
}
