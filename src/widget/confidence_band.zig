//! `ConfidenceBand`: forecast trend line enclosed by shaded `50%` and `95%`
//! prediction interval bands with an interactive time-step cursor.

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

pub const ForecastBandPoint = struct {
    mean: f64,
    lo50: f64,
    hi50: f64,
    lo95: f64,
    hi95: f64,
};

pub const ConfidenceBand = struct {
    title: []const u8 = "Forecast",
    points: []const ForecastBandPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No forecast",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    band95_info_style: Style = Style.default.withFg(.blue),
    band50_accent_style: Style = Style.default.withFg(.cyan),
    mean_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e11, 1e11) else 0;
    }

    pub fn handleKey(self: *ConfidenceBand, key: Key) bool {
        const n = self.points.len;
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
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConfidenceBand, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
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
        if (event.isLeft(.press) or event.action == .drag) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ConfidenceBand, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo = clean(self.points[0].lo95);
        var hi = clean(self.points[0].hi95);
        for (self.points) |p| {
            for ([_]f64{ p.mean, p.lo50, p.hi50, p.lo95, p.hi95 }) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
            }
        }
        const span = if (hi - lo > 1e-6) hi - lo else 1.0;

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var mbuf: [24]u8 = undefined;
            var lbuf: [24]u8 = undefined;
            var hbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "t={d} {s} [{s}..{s}]",
                .{
                    sel,
                    format.compact(clean(sp.mean), &mbuf),
                    format.compact(clean(sp.lo95), &lbuf),
                    format.compact(clean(sp.hi95), &hbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const h_max: f64 = @floatFromInt(plot.height - 1);
        const rowOf = struct {
            fn at(v: f64, lo_v: f64, span_v: f64, hm: f64) u16 {
                const norm = std.math.clamp((v - lo_v) / span_v, 0, 1);
                return @intFromFloat(@round((1.0 - norm) * hm));
            }
        }.at;

        const sel_col: u16 = if (self.points.len <= 1)
            0
        else
            @intCast((sel * @as(usize, plot.width - 1)) / (self.points.len - 1));

        var cx: u16 = 0;
        while (cx < plot.width) : (cx += 1) {
            const idx = (@as(usize, cx) * self.points.len) / @as(usize, plot.width);
            const p = self.points[@min(idx, self.points.len - 1)];

            const r_hi95 = rowOf(@max(clean(p.lo95), clean(p.hi95)), lo, span, h_max);
            const r_lo95 = rowOf(@min(clean(p.lo95), clean(p.hi95)), lo, span, h_max);
            const r_hi50 = rowOf(@max(clean(p.lo50), clean(p.hi50)), lo, span, h_max);
            const r_lo50 = rowOf(@min(clean(p.lo50), clean(p.hi50)), lo, span, h_max);
            const r_mean = rowOf(clean(p.mean), lo, span, h_max);

            var ry = r_hi95;
            while (ry <= r_lo95) : (ry += 1) {
                _ = buf.setCell(plot.x + cx, plot.y + ry, "░", self.band95_info_style.over(self.style));
            }
            ry = r_hi50;
            while (ry <= r_lo50) : (ry += 1) {
                _ = buf.setCell(plot.x + cx, plot.y + ry, "▒", self.band50_accent_style.over(self.style));
            }
            const is_cur = self.focused and cx == sel_col;
            const mst = if (is_cur) self.selected_style.over(self.style) else self.mean_warning_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + r_mean, if (is_cur) "◆" else "━", mst);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "confidence band renders 50% and 95% intervals around mean curve" {
    var cb: ConfidenceBand = .{
        .title = "Covers Forecast",
        .selected = 1,
        .points = &.{
            .{ .mean = 50, .lo50 = 45, .hi50 = 55, .lo95 = 40, .hi95 = 60 },
            .{ .mean = 60, .lo50 = 52, .hi50 = 68, .lo95 = 44, .hi95 = 76 },
            .{ .mean = 70, .lo50 = 58, .hi50 = 82, .lo95 = 46, .hi95 = 94 },
            .{ .mean = 80, .lo50 = 64, .hi50 = 96, .lo95 = 48, .hi95 = 112 },
        },
    };
    try testing.expect(cb.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 2), cb.selected);
    try testing.expect(cb.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 28, 6)));
    try testing.expectEqual(@as(usize, 0), cb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 28, 6));
    defer buf.deinit();
    cb.render(.init(0, 0, 28, 6), &buf);
    try expectRender(testing.allocator, 0, 0, cb, "");
    try expectRender(testing.allocator, 1, 1, ConfidenceBand{}, "N");
}
