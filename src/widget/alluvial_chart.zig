//! `AlluvialChart`: multi-stage categorical flow ribbons tracking cohort
//! transitions across three or more ordered stages.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AlluvialStage = struct {
    name: []const u8,
    categories: []const []const u8,
};

pub const AlluvialFlow = struct {
    /// Category index at each stage (`nodes.len >= stages.len`).
    nodes: []const usize,
    weight: f64,
};

pub const AlluvialChart = struct {
    title: []const u8 = "Alluvial",
    stages: []const AlluvialStage = &.{},
    flows: []const AlluvialFlow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No flows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    pillar_border_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    const max_stages = 8;
    const max_cats = 8;
    const max_flows = 32;

    const SegmentBand = struct {
        left: f64,
        right: f64,
        thick: f64,
        color: Color,
        highlighted: bool,
    };

    fn cleanWeight(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e12) else 0;
    }

    fn paletteColor(self: AlluvialChart, idx: usize) Color {
        const st = switch (idx % 4) {
            0 => self.primary_accent_style,
            1 => self.secondary_success_style,
            2 => self.tertiary_warning_style,
            else => self.quaternary_info_style,
        };
        return st.fg;
    }

    pub fn handleKey(self: *AlluvialChart, key: Key) bool {
        const n = self.flows.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = (cur + 1) % n;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AlluvialChart, event: MouseEvent, area: Rect) bool {
        const n = self.flows.len;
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
            const rel: usize = event.row - area.y;
            self.selected = @min((rel * n) / @as(usize, @max(area.height, 1)), n - 1);
            return true;
        }
        return false;
    }

    fn hitBand(bands: []const SegmentBand, bend: f64, half: usize) ?struct { color: Color, hi: bool } {
        const y = @as(f64, @floatFromInt(half)) + 0.5;
        // Prefer highlighted flow on overlap.
        for (bands) |b| {
            if (!b.highlighted) continue;
            const top = b.left + (b.right - b.left) * bend;
            if (y >= top and y < top + @max(b.thick, 0.85)) return .{ .color = b.color, .hi = true };
        }
        for (bands) |b| {
            const top = b.left + (b.right - b.left) * bend;
            if (y >= top and y < top + b.thick) return .{ .color = b.color, .hi = false };
        }
        return null;
    }

    pub fn render(self: AlluvialChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const s_count = @min(self.stages.len, max_stages);
        const f_count = @min(self.flows.len, max_flows);
        if (s_count < 2 or f_count == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var total: f64 = 0;
        for (self.flows[0..f_count]) |fl| {
            if (fl.nodes.len >= s_count) total += cleanWeight(fl.weight);
        }
        if (!(total > 0)) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, f_count - 1);
        const sflow = self.flows[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var wbuf: [24]u8 = undefined;
            const first_cat = if (sflow.nodes.len > 0 and sflow.nodes[0] < self.stages[0].categories.len)
                self.stages[0].categories[sflow.nodes[0]]
            else
                "?";
            const last_s = s_count - 1;
            const last_cat = if (sflow.nodes.len > last_s and sflow.nodes[last_s] < self.stages[last_s].categories.len)
                self.stages[last_s].categories[sflow.nodes[last_s]]
            else
                "?";
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}->{s} ({s})",
                .{ first_cat, last_cat, format.compact(cleanWeight(sflow.weight), &wbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty() or body.width < s_count) return;

        // Compute stage x columns.
        var stage_x: [max_stages]u16 = .{0} ** max_stages;
        for (0..s_count) |si| {
            stage_x[si] = @intCast((si * @as(usize, body.width - 1)) / (s_count - 1));
        }

        // Optional stage title row when height >= 4.
        if (body.height >= 4) {
            const stage_hdr_y = body.y;
            for (0..s_count) |si| {
                const name = self.stages[si].name;
                const avail_w: u16 = if (si + 1 < s_count)
                    @max(@as(u16, 1), stage_x[si + 1] -| stage_x[si])
                else
                    body.width - stage_x[si];
                const draw_x = if (si + 1 == s_count and body.width > name.len)
                    body.x + body.width - @as(u16, @intCast(@min(name.len, body.width)))
                else
                    body.x + stage_x[si];
                rows.cut(.init(draw_x, stage_hdr_y, avail_w, 1), name, meta, buf);
            }
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        // Compute category totals and start positions (in half-rows) at each stage.
        const halves: f64 = @as(f64, @floatFromInt(body.height)) * 2.0;
        var cat_totals: [max_stages][max_cats]f64 = .{.{0} ** max_cats} ** max_stages;
        var max_active_cats: usize = 1;
        for (0..s_count) |si| {
            const c_lim = @min(self.stages[si].categories.len, max_cats);
            for (self.flows[0..f_count]) |fl| {
                if (fl.nodes.len < s_count) continue;
                const ci = fl.nodes[si];
                if (ci < c_lim) cat_totals[si][ci] += cleanWeight(fl.weight);
            }
            var active: usize = 0;
            for (0..c_lim) |ci| {
                if (cat_totals[si][ci] > 0) active += 1;
            }
            max_active_cats = @max(max_active_cats, active);
        }

        const gap_units: f64 = if (halves > @as(f64, @floatFromInt(max_active_cats)) * 2.0) 1.0 else 0.0;
        const max_gaps: f64 = @as(f64, @floatFromInt(max_active_cats - 1)) * gap_units;
        const scale = @max(0.0, halves - max_gaps) / total;

        var cat_starts: [max_stages][max_cats]f64 = .{.{0} ** max_cats} ** max_stages;
        for (0..s_count) |si| {
            const c_lim = @min(self.stages[si].categories.len, max_cats);
            var cursor_y: f64 = 0;
            for (0..c_lim) |ci| {
                cat_starts[si][ci] = cursor_y;
                if (cat_totals[si][ci] > 0) {
                    cursor_y += cat_totals[si][ci] * scale + gap_units;
                }
            }
        }

        // Flow offsets within each stage category.
        var cat_cursors = cat_starts;
        var flow_y: [max_flows][max_stages]f64 = .{.{0} ** max_stages} ** max_flows;
        for (self.flows[0..f_count], 0..) |fl, fi| {
            if (fl.nodes.len < s_count) continue;
            const thick = cleanWeight(fl.weight) * scale;
            for (0..s_count) |si| {
                const c_lim = @min(self.stages[si].categories.len, max_cats);
                const ci = fl.nodes[si];
                if (ci < c_lim) {
                    flow_y[fi][si] = cat_cursors[si][ci];
                    cat_cursors[si][ci] += thick;
                }
            }
        }

        // Render smooth half-block ribbons between consecutive stage columns.
        for (0..s_count - 1) |si| {
            const x0 = stage_x[si];
            const x1 = stage_x[si + 1];
            if (x1 <= x0 + 1) continue;

            var bands: [max_flows]SegmentBand = undefined;
            var b_len: usize = 0;
            for (self.flows[0..f_count], 0..) |fl, fi| {
                if (fl.nodes.len < s_count) continue;
                const c0 = fl.nodes[0];
                const is_hi = self.focused and fi == sel;
                bands[b_len] = .{
                    .left = flow_y[fi][si],
                    .right = flow_y[fi][si + 1],
                    .thick = cleanWeight(fl.weight) * scale,
                    .color = if (is_hi) self.selected_style.fg else self.paletteColor(c0),
                    .highlighted = is_hi,
                };
                b_len += 1;
            }

            const seg_w = x1 - x0 - 1;
            var dx: u16 = 0;
            while (dx < seg_w) : (dx += 1) {
                const t = (@as(f64, @floatFromInt(dx)) + 0.5) / @as(f64, @floatFromInt(seg_w));
                const bend = t * t * (3.0 - 2.0 * t);
                var ry: u16 = 0;
                while (ry < body.height) : (ry += 1) {
                    const up = hitBand(bands[0..b_len], bend, @as(usize, ry) * 2);
                    const dn = hitBand(bands[0..b_len], bend, @as(usize, ry) * 2 + 1);
                    const cx = body.x + x0 + 1 + dx;
                    const cy = body.y + ry;
                    if (up) |a| {
                        var st = Style.default.withFg(a.color).over(self.style);
                        if (a.hi) st = st.withBold();
                        if (dn) |b| {
                            if (a.color.eql(b.color)) {
                                _ = buf.setCell(cx, cy, "█", st);
                            } else {
                                _ = buf.setCell(cx, cy, "▀", st.withBg(b.color));
                            }
                        } else {
                            _ = buf.setCell(cx, cy, "▀", st);
                        }
                    } else if (dn) |b| {
                        var st = Style.default.withFg(b.color).over(self.style);
                        if (b.hi) st = st.withBold();
                        _ = buf.setCell(cx, cy, "▄", st);
                    }
                }
            }
        }

        // Draw stage node pillars on top.
        for (0..s_count) |si| {
            const c_lim = @min(self.stages[si].categories.len, max_cats);
            const px = body.x + stage_x[si];
            for (0..c_lim) |ci| {
                const thick = cat_totals[si][ci] * scale;
                if (!(thick > 0)) continue;
                const y0_f = cat_starts[si][ci] / 2.0;
                const y1_f = (cat_starts[si][ci] + thick) / 2.0;
                const r0: u16 = @intFromFloat(@min(@floor(y0_f), @as(f64, @floatFromInt(body.height - 1))));
                const r1: u16 = @intFromFloat(@min(@max(@floor(y1_f - 0.01), @floor(y0_f)), @as(f64, @floatFromInt(body.height - 1))));
                const is_sel_cat = self.focused and sflow.nodes.len > si and sflow.nodes[si] == ci;
                const pst = if (is_sel_cat)
                    self.selected_style.over(self.style)
                else
                    Style.default.withFg(self.paletteColor(ci)).over(self.pillar_border_style).over(self.style);
                var ry = r0;
                while (ry <= r1) : (ry += 1) {
                    _ = buf.setCell(px, body.y + ry, "┃", pst);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "alluvial chart renders multi-stage flow ribbons across 3 steps" {
    var ac: AlluvialChart = .{
        .title = "Diner Journey",
        .stages = &.{
            .{ .name = "Source", .categories = &.{ "Walk-in", "Booking" } },
            .{ .name = "Seat", .categories = &.{ "Counter", "Table" } },
            .{ .name = "Return", .categories = &.{ "Repeat", "Once" } },
        },
        .flows = &.{
            .{ .nodes = &.{ 0, 0, 0 }, .weight = 30 },
            .{ .nodes = &.{ 0, 1, 1 }, .weight = 15 },
            .{ .nodes = &.{ 1, 1, 0 }, .weight = 40 },
            .{ .nodes = &.{ 1, 0, 1 }, .weight = 10 },
        },
    };
    try testing.expect(ac.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ac.selected);
    try testing.expect(ac.handleMouse(.{ .col = 5, .row = 2, .button = .left, .action = .press }, .init(0, 0, 42, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 7));
    defer buf.deinit();
    ac.render(.init(0, 0, 42, 7), &buf);
    try expectRender(testing.allocator, 0, 0, ac, "");
    try expectRender(testing.allocator, 1, 1, AlluvialChart{}, "N");
}
