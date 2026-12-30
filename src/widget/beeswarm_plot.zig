//! `BeeswarmPlot`: non-overlapping jittered strip of individual observations
//! per category around group median markers.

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

pub const BeeswarmGroup = struct {
    label: []const u8,
    values: []const f64,
};

pub const BeeswarmPlot = struct {
    title: []const u8 = "Beeswarm",
    groups: []const BeeswarmGroup = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No observations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dot_accent_style: Style = Style.default.withFg(.cyan),
    dense_info_style: Style = Style.default.withFg(.green).withBold(),
    median_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e9, 1e9) else 0;
    }

    fn groupMean(vals: []const f64) f64 {
        if (vals.len == 0) return 0;
        var sum: f64 = 0;
        for (vals) |v| sum += clean(v);
        return sum / @as(f64, @floatFromInt(vals.len));
    }

    pub fn handleKey(self: *BeeswarmPlot, key: Key) bool {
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

    pub fn handleMouse(self: *BeeswarmPlot, event: MouseEvent, area: Rect) bool {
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

    pub fn render(self: BeeswarmPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var any_vals = false;
        var lo: f64 = 1e9;
        var hi: f64 = -1e9;
        for (self.groups) |g| {
            for (g.values) |raw| {
                const v = clean(raw);
                lo = @min(lo, v);
                hi = @max(hi, v);
                any_vals = true;
            }
        }
        if (self.groups.len == 0 or !any_vals) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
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
                "{s} n={d} μ={s}",
                .{ sg.label, sg.values.len, format.compact(groupMean(sg.values), &mbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const label_w: u16 = if (body.width >= 16) @min(8, body.width / 3) else 0;
        const lane_h: u16 = @max(1, body.height / @as(u16, @intCast(@min(self.groups.len, @as(usize, body.height)))));
        const visible_groups = @min(self.groups.len, @as(usize, body.height / lane_h));

        for (0..visible_groups) |gi| {
            const g = self.groups[gi];
            const gy = body.y + @as(u16, @intCast(gi)) * lane_h;
            const cy = gy + lane_h / 2;
            const is_sel = gi == sel and self.focused;

            if (label_w > 0) {
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else meta;
                rows.cut(.init(body.x, cy, label_w -| 1, 1), g.label, lbl_st, buf);
            }

            const strip: Rect = .init(body.x + label_w, gy, body.width - label_w, lane_h);
            if (strip.isEmpty()) continue;

            var rx: u16 = strip.x;
            while (rx < strip.right()) : (rx += 1) {
                _ = buf.setCell(rx, cy, "·", self.axis_style.over(self.style));
            }

            // Deterministic collision-avoiding swarm placement across strip columns/sub-rows.
            var counts: [128]u8 = .{0} ** 128;
            const max_cols = @min(@as(usize, strip.width), counts.len);
            for (g.values) |raw| {
                const norm = std.math.clamp((clean(raw) - lo) / span, 0, 1);
                const col_idx: usize = @min(@as(usize, @intFromFloat(@round(norm * @as(f64, @floatFromInt(max_cols - 1))))), max_cols - 1);
                const seen = counts[col_idx];
                counts[col_idx] +|= 1;

                var dy: i16 = 0;
                if (lane_h >= 3 and seen > 0) {
                    dy = if (seen % 2 == 1) -1 else 1;
                }
                const py_i = std.math.clamp(@as(i32, cy) + dy, @as(i32, gy), @as(i32, gy + lane_h - 1));
                const py: u16 = @intCast(py_i);
                const px: u16 = strip.x + @as(u16, @intCast(col_idx));
                const glyph: []const u8 = if (seen >= 2 and lane_h == 1) "●" else "•";
                const dst = if (seen >= 2) self.dense_info_style.over(self.style) else self.dot_accent_style.over(self.style);
                _ = buf.setCell(px, py, glyph, dst);
            }

            if (g.values.len > 0) {
                const m_norm = std.math.clamp((groupMean(g.values) - lo) / span, 0, 1);
                const mx = strip.x + @as(u16, @intFromFloat(@round(m_norm * @as(f64, @floatFromInt(strip.width - 1)))));
                const mst = if (is_sel) self.selected_style.over(self.style) else self.median_warning_style.over(self.style);
                _ = buf.setCell(mx, cy, "◆", mst);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "beeswarm plot renders jittered dots and mean diamond per category" {
    var bs: BeeswarmPlot = .{
        .title = "Prep Swarm",
        .groups = &.{
            .{ .label = "Broth", .values = &.{ 5, 6, 6, 7, 9 } },
            .{ .label = "Grill", .values = &.{ 8, 9, 10, 10, 12 } },
        },
    };
    try expectRender(
        testing.allocator,
        28,
        4,
        bs,
        \\Prep Swarm   Broth n=5 μ=6.6
        \\Broth   •··•◆•·····•········
        \\Grill   ········•··•·◆•····•
        ,
    );
    try testing.expect(bs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bs.selected);
    try testing.expect(bs.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 28, 4)));
    try testing.expectEqual(@as(usize, 0), bs.selected);
    try expectRender(testing.allocator, 0, 0, bs, "");
    try expectRender(testing.allocator, 1, 1, BeeswarmPlot{}, "N");
}
