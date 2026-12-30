//! `StreamGraph`: center-baseline stacked organic ThemeRiver flow layers
//! showing category volume shifts over time at half-block resolution.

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

pub const StreamLayer = struct {
    name: []const u8,
    values: []const f64,
};

pub const StreamGraph = struct {
    title: []const u8 = "StreamGraph",
    layers: []const StreamLayer = &.{},
    selected_layer: usize = 0,
    selected_step: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No layers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    quaternary_info_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withFg(.bright_white).withBold(),

    const max_layers: usize = 12;

    fn cleanVal(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e11) else 0;
    }

    fn layerColor(self: StreamGraph, li: usize) Color {
        const st = switch (li % 4) {
            0 => self.primary_accent_style,
            1 => self.secondary_success_style,
            2 => self.tertiary_warning_style,
            else => self.quaternary_info_style,
        };
        return st.fg;
    }

    fn maxSteps(self: StreamGraph) usize {
        var m: usize = 0;
        for (self.layers[0..@min(self.layers.len, max_layers)]) |ly| {
            m = @max(m, ly.values.len);
        }
        return m;
    }

    fn sampleLayer(layer: StreamLayer, pos: f64) f64 {
        if (layer.values.len == 0) return 0;
        if (layer.values.len == 1) return cleanVal(layer.values[0]);
        const clamped = std.math.clamp(pos, 0, @as(f64, @floatFromInt(layer.values.len - 1)));
        const idx0: usize = @intFromFloat(@floor(clamped));
        const idx1 = @min(idx0 + 1, layer.values.len - 1);
        const frac = clamped - @as(f64, @floatFromInt(idx0));
        const smooth = frac * frac * (3.0 - 2.0 * frac);
        const v0 = cleanVal(layer.values[idx0]);
        const v1 = cleanVal(layer.values[idx1]);
        return v0 + (v1 - v0) * smooth;
    }

    pub fn handleKey(self: *StreamGraph, key: Key) bool {
        const l_cnt = @min(self.layers.len, max_layers);
        const steps = self.maxSteps();
        if (!self.focused or l_cnt == 0 or steps == 0) return false;
        const cl = @min(self.selected_layer, l_cnt - 1);
        const cs = @min(self.selected_step, steps - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_layer = if (cl == 0) l_cnt - 1 else cl - 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_layer = (cl + 1) % l_cnt;
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_step = cs -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_step = @min(cs + 1, steps - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StreamGraph, event: MouseEvent, area: Rect) bool {
        const l_cnt = @min(self.layers.len, max_layers);
        const steps = self.maxSteps();
        if (l_cnt == 0 or steps == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cs = @min(self.selected_step, steps - 1);
        if (event.action == .scroll_up) {
            self.selected_step = cs -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_step = @min(cs + 1, steps - 1);
            return true;
        }
        if (event.isLeft(.press) or event.action == .drag) {
            const rel: usize = event.col - area.x;
            self.selected_step = @min((rel * steps) / @as(usize, area.width), steps - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: StreamGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const l_cnt = @min(self.layers.len, max_layers);
        const steps = self.maxSteps();
        if (l_cnt == 0 or steps == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_sum: f64 = 0;
        for (0..steps) |ti| {
            var s: f64 = 0;
            for (self.layers[0..l_cnt]) |ly| {
                if (ti < ly.values.len) s += cleanVal(ly.values[ti]);
            }
            max_sum = @max(max_sum, s);
        }
        if (!(max_sum > 0)) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_l = @min(self.selected_layer, l_cnt - 1);
        const sel_t = @min(self.selected_step, steps - 1);
        const sel_val = if (sel_t < self.layers[sel_l].values.len) cleanVal(self.layers[sel_l].values[sel_t]) else 0;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var vbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} t={d} {s}",
                .{ self.layers[sel_l].name, sel_t, format.compact(sel_val, &vbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const halves: f64 = @as(f64, @floatFromInt(plot.height)) * 2.0;
        const center_h = halves * 0.5;
        const scale = (halves * 0.92) / max_sum;
        const w_den: f64 = @floatFromInt(@max(plot.width - 1, 1));
        const t_max: f64 = @floatFromInt(steps - 1);

        var cx: u16 = 0;
        while (cx < plot.width) : (cx += 1) {
            const pos = if (plot.width <= 1) 0 else (@as(f64, @floatFromInt(cx)) / w_den) * t_max;
            var vals: [max_layers]f64 = .{0} ** max_layers;
            var col_sum: f64 = 0;
            for (0..l_cnt) |li| {
                vals[li] = sampleLayer(self.layers[li], pos) * scale;
                col_sum += vals[li];
            }
            const y_base = center_h - 0.5 * col_sum;

            const hitAt = struct {
                fn find(
                    sg: StreamGraph,
                    vs: *const [max_layers]f64,
                    cnt: usize,
                    base: f64,
                    half_idx: usize,
                    active_l: usize,
                ) ?struct { color: Color, hi: bool } {
                    const y = @as(f64, @floatFromInt(half_idx)) + 0.5;
                    var cur = base;
                    for (0..cnt) |li| {
                        const next = cur + vs[li];
                        if (y >= cur and y < next) {
                            if (sg.focused and li == active_l) {
                                return .{ .color = sg.selected_style.fg, .hi = true };
                            }
                            return .{ .color = sg.layerColor(li), .hi = false };
                        }
                        cur = next;
                    }
                    return null;
                }
            }.find;

            var ry: u16 = 0;
            while (ry < plot.height) : (ry += 1) {
                const up = hitAt(self, &vals, l_cnt, y_base, @as(usize, ry) * 2, sel_l);
                const dn = hitAt(self, &vals, l_cnt, y_base, @as(usize, ry) * 2 + 1, sel_l);
                if (up) |a| {
                    var st = Style.default.withFg(a.color).over(self.style);
                    if (a.hi) st = st.withBold();
                    if (dn) |b| {
                        if (a.color.eql(b.color)) {
                            _ = buf.setCell(plot.x + cx, plot.y + ry, "█", st);
                        } else {
                            _ = buf.setCell(plot.x + cx, plot.y + ry, "▀", st.withBg(b.color));
                        }
                    } else {
                        _ = buf.setCell(plot.x + cx, plot.y + ry, "▀", st);
                    }
                } else if (dn) |b| {
                    var st = Style.default.withFg(b.color).over(self.style);
                    if (b.hi) st = st.withBold();
                    _ = buf.setCell(plot.x + cx, plot.y + ry, "▄", st);
                }
            }
        }

        // Draw cursor diamond at `(selected_step, midpoint of selected_layer)` when focused.
        if (self.focused) {
            const cur_x: u16 = if (steps <= 1)
                0
            else
                @intCast((sel_t * @as(usize, plot.width - 1)) / (steps - 1));
            const pos = @as(f64, @floatFromInt(sel_t));
            var col_sum: f64 = 0;
            var before_sel: f64 = 0;
            var sel_thick: f64 = 0;
            for (0..l_cnt) |li| {
                const v = sampleLayer(self.layers[li], pos) * scale;
                if (li < sel_l) before_sel += v;
                if (li == sel_l) sel_thick = v;
                col_sum += v;
            }
            const mid_half = (center_h - 0.5 * col_sum) + before_sel + 0.5 * sel_thick;
            const cur_y: u16 = @intFromFloat(@round(std.math.clamp(mid_half * 0.5, 0, @as(f64, @floatFromInt(plot.height - 1)))));
            _ = buf.setCell(plot.x + cur_x, plot.y + cur_y, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stream graph renders center-baseline organic stacked layers" {
    var sg: StreamGraph = .{
        .title = "Order Mix",
        .layers = &.{
            .{ .name = "Ramen", .values = &.{ 12, 24, 38, 30, 18 } },
            .{ .name = "Gyoza", .values = &.{ 8, 16, 22, 25, 14 } },
            .{ .name = "Drinks", .values = &.{ 4, 10, 20, 32, 28 } },
        },
    };
    try testing.expect(sg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sg.selected_layer);
    try testing.expect(sg.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), sg.selected_step);
    try testing.expect(sg.handleMouse(.{ .col = 12, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 7));
    defer buf.deinit();
    sg.render(.init(0, 0, 36, 7), &buf);
    try expectRender(testing.allocator, 0, 0, sg, "");
    try expectRender(testing.allocator, 1, 1, StreamGraph{}, "N");
}
