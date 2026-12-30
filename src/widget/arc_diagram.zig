//! `ArcDiagram`: linear node axis with semicircular above/below Braille arcs
//! weighted by link strength and direction.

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

pub const ArcLink = struct {
    source: usize,
    target: usize,
    weight: f64 = 1.0,
    /// When `true`, draws the semicircular arc below the linear node axis.
    below: bool = false,
};

pub const ArcDiagram = struct {
    title: []const u8 = "Arc Diagram",
    nodes: []const []const u8 = &.{},
    links: []const ArcLink = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    above_accent_style: Style = Style.default.withFg(.cyan),
    below_info_style: Style = Style.default.withFg(.magenta),
    heavy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    node_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanWeight(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e9) else 0;
    }

    pub fn handleKey(self: *ArcDiagram, key: Key) bool {
        const n = self.links.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected = (cur + 1) % n;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ArcDiagram, event: MouseEvent, area: Rect) bool {
        const n = self.links.len;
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

    fn drawArc(dots: *canvas.Canvas, x0: f64, x1: f64, sign: f64) void {
        const mid = 0.5 * (x0 + x1);
        const rad = 0.5 * @abs(x1 - x0);
        if (rad < 1e-4) return;
        const steps: usize = 28;
        var px = x0;
        var py: f64 = 0;
        for (1..steps + 1) |si| {
            const theta = (@as(f64, @floatFromInt(si)) / @as(f64, @floatFromInt(steps))) * std.math.pi;
            const nx = mid - rad * @cos(theta);
            const ny = sign * rad * @sin(theta);
            dots.line(px, py, nx, ny);
            px = nx;
            py = ny;
        }
    }

    pub fn render(self: ArcDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.nodes.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var has_below = false;
        var max_w: f64 = 1.0;
        for (self.links) |lk| {
            if (lk.below) has_below = true;
            max_w = @max(max_w, cleanWeight(lk.weight));
        }

        const sel = if (self.links.len > 0) @min(self.selected, self.links.len - 1) else 0;
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.links.len > 0) {
                const sl = self.links[sel];
                const sn = if (sl.source < self.nodes.len) self.nodes[sl.source] else "?";
                const tn = if (sl.target < self.nodes.len) self.nodes[sl.target] else "?";
                var wbuf: [24]u8 = undefined;
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{s}<->{s} w={s}",
                    .{ sn, tn, format.compact(cleanWeight(sl.weight), &wbuf) },
                    meta,
                    buf,
                );
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Reserve bottom label row when all arcs are above and height >= 3.
        const label_below = !has_below and body.height >= 3;
        const label_y: ?u16 = if (label_below) body.y + body.height - 1 else null;
        if (label_below) body.height -= 1;

        const max_coord: f64 = @floatFromInt(@max(self.nodes.len - 1, 1));
        const max_rad = @max(0.5 * max_coord, 0.5);
        const y_min: f64 = if (has_below) -max_rad * 1.05 else -0.05;
        const y_max: f64 = max_rad * 1.05;

        var dots = canvas.Canvas.init(buf, body);
        dots.x_bounds = .{ -0.25, max_coord + 0.25 };
        dots.y_bounds = .{ y_min, y_max };

        for (self.links, 0..) |lk, li| {
            if (lk.source >= self.nodes.len or lk.target >= self.nodes.len or lk.source == lk.target) continue;
            if (self.focused and li == sel) continue;
            const w = cleanWeight(lk.weight);
            dots.style = if (w >= max_w * 0.75)
                self.heavy_warning_style.over(self.style)
            else if (lk.below)
                self.below_info_style.over(self.style)
            else
                self.above_accent_style.over(self.style);
            drawArc(
                &dots,
                @floatFromInt(@min(lk.source, lk.target)),
                @floatFromInt(@max(lk.source, lk.target)),
                if (lk.below) -1.0 else 1.0,
            );
        }

        // Draw selected link arc last so its style dominates.
        if (self.links.len > 0) {
            const sl = self.links[sel];
            if (sl.source < self.nodes.len and sl.target < self.nodes.len and sl.source != sl.target) {
                dots.style = self.heavy_warning_style.over(self.style);
                drawArc(
                    &dots,
                    @floatFromInt(@min(sl.source, sl.target)),
                    @floatFromInt(@max(sl.source, sl.target)),
                    if (sl.below) -1.0 else 1.0,
                );
            }
        }

        // Draw horizontal node baseline and node markers.
        const axis_norm = (0.0 - y_min) / (y_max - y_min);
        const axis_row: u16 = @intFromFloat(@round((1.0 - std.math.clamp(axis_norm, 0, 1)) * @as(f64, @floatFromInt(body.height - 1))));
        const ay = body.y + axis_row;
        var ax: u16 = 0;
        while (ax < body.width) : (ax += 1) {
            _ = buf.setCell(body.x + ax, ay, "─", self.axis_style.over(self.style));
        }

        const x_span = max_coord + 0.5;
        const w_max: f64 = @floatFromInt(body.width - 1);
        for (self.nodes, 0..) |name, ni| {
            const nx = (@as(f64, @floatFromInt(ni)) + 0.25) / x_span;
            const cx: u16 = @intFromFloat(@round(std.math.clamp(nx, 0, 1) * w_max));
            const is_ep = self.focused and self.links.len > 0 and
                (self.links[sel].source == ni or self.links[sel].target == ni);
            const nst = if (is_ep) self.selected_style.over(self.style) else self.node_success_style.over(self.style);
            _ = buf.setCell(body.x + cx, ay, if (is_ep) "◆" else "●", nst);

            if (label_y) |ly| {
                const max_lbl: u16 = @max(@as(u16, 1), body.width / @as(u16, @intCast(@max(self.nodes.len, 1))));
                const lx = body.x + (cx -| (max_lbl / 3));
                const rem = (body.x + body.width) -| lx;
                rows.cut(.init(lx, ly, @min(max_lbl -| 1, rem), 1), name, if (is_ep) self.header_style.over(self.style) else meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "arc diagram renders above and below semicircular arcs between linear nodes" {
    var ad: ArcDiagram = .{
        .title = "Station Handoffs",
        .nodes = &.{ "Prep", "Wok", "Grill", "Plating", "Pass" },
        .links = &.{
            .{ .source = 0, .target = 1, .weight = 12 },
            .{ .source = 0, .target = 2, .weight = 9 },
            .{ .source = 1, .target = 3, .weight = 14 },
            .{ .source = 2, .target = 4, .weight = 6, .below = true },
            .{ .source = 0, .target = 4, .weight = 18 },
        },
    };
    try testing.expect(ad.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), ad.selected);
    try testing.expect(ad.handleMouse(.{ .col = 10, .row = 3, .button = .left, .action = .press }, .init(0, 0, 42, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 42, 7));
    defer buf.deinit();
    ad.render(.init(0, 0, 42, 7), &buf);
    try expectRender(testing.allocator, 0, 0, ad, "");
    try expectRender(testing.allocator, 1, 1, ArcDiagram{}, "N");
}
