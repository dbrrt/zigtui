//! `TernaryPlot`: three-component barycentric simplex triangle plot for
//! compositional ratios summing to `100%`.

const canvas = @import("canvas.zig");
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

pub const TernaryPoint = struct {
    label: []const u8 = "",
    a: f64,
    b: f64,
    c: f64,
};

pub const TernaryPlot = struct {
    title: []const u8 = "Ternary",
    apex_a: []const u8 = "A",
    apex_b: []const u8 = "B",
    apex_c: []const u8 = "C",
    points: []const TernaryPoint = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No compositions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    point_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    grid_muted_style: Style = Style.default.withDim(),
    axis_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const tri_h = 0.8660254037844386; // sqrt(3) / 2

    fn cleanComp(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e9) else 0;
    }

    pub fn normalized(pt: TernaryPoint) [3]f64 {
        const a = cleanComp(pt.a);
        const b = cleanComp(pt.b);
        const c = cleanComp(pt.c);
        const s = a + b + c;
        if (!(s > 0)) return .{ 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0 };
        return .{ a / s, b / s, c / s };
    }

    fn baryToXY(abc: [3]f64) [2]f64 {
        // Apex A = top (0.5, tri_h), Apex C = bottom-left (0, 0), Apex B = bottom-right (1, 0).
        return .{
            0.5 * (2.0 * abc[1] + abc[0]),
            tri_h * abc[0],
        };
    }

    pub fn handleKey(self: *TernaryPlot, key: Key) bool {
        const n = self.points.len;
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

    pub fn handleMouse(self: *TernaryPlot, event: MouseEvent, area: Rect) bool {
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
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: TernaryPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.points.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.points.len - 1);
        const sp = self.points[sel];
        const abc = normalized(sp);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const pa: u32 = @intFromFloat(@round(abc[0] * 100.0));
            const pb: u32 = @intFromFloat(@round(abc[1] * 100.0));
            const pc: u32 = @intFromFloat(@round(abc[2] * 100.0));
            if (sp.label.len > 0) {
                hdr = rows.rightFmt(hdr, 6, "{s} {d}/{d}/{d}%", .{ sp.label, pa, pb, pc }, meta, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d}/{d}/{d}%", .{ pa, pb, pc }, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -0.08, 1.08 };
        dots.y_bounds = .{ -0.05, tri_h + 0.06 };

        // Internal 50% simplex grid triangle.
        dots.style = self.grid_muted_style.over(self.style);
        const m_ab = baryToXY(.{ 0.5, 0.5, 0.0 });
        const m_bc = baryToXY(.{ 0.0, 0.5, 0.5 });
        const m_ca = baryToXY(.{ 0.5, 0.0, 0.5 });
        dots.line(m_ab[0], m_ab[1], m_bc[0], m_bc[1]);
        dots.line(m_bc[0], m_bc[1], m_ca[0], m_ca[1]);
        dots.line(m_ca[0], m_ca[1], m_ab[0], m_ab[1]);

        // Outer simplex boundary.
        dots.style = self.axis_style.over(self.style);
        dots.line(0, 0, 1, 0);
        dots.line(1, 0, 0.5, tri_h);
        dots.line(0.5, tri_h, 0, 0);

        // Apex labels.
        if (plot.width >= 12 and plot.height >= 3) {
            const top_w: u16 = @intCast(@min(self.apex_a.len, plot.width));
            const top_x = plot.x + (plot.width - top_w) / 2;
            rows.cut(.init(top_x, plot.y, top_w, 1), self.apex_a, meta, buf);
            rows.cut(.init(plot.x, plot.y + plot.height - 1, @min(@as(u16, 6), plot.width / 3), 1), self.apex_c, meta, buf);
            const bw: u16 = @intCast(@min(self.apex_b.len, @min(@as(usize, 6), plot.width / 3)));
            rows.cut(.init(plot.x + plot.width - bw, plot.y + plot.height - 1, bw, 1), self.apex_b, meta, buf);
        }

        // Plot compositional points.
        const x_lo = -0.08;
        const x_span = 1.16;
        const y_lo = -0.05;
        const y_span = tri_h + 0.11;
        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        for (self.points, 0..) |pt, i| {
            const xy = baryToXY(normalized(pt));
            const nx = std.math.clamp((xy[0] - x_lo) / x_span, 0, 1);
            const ny = std.math.clamp((xy[1] - y_lo) / y_span, 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            const is_sel = self.focused and i == sel;
            const pst = if (is_sel) self.selected_style.over(self.style) else self.point_accent_style.over(self.style);
            _ = buf.setCell(plot.x + cx, plot.y + cy, if (is_sel) "◆" else "●", pst);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ternary plot projects barycentric compositions onto simplex triangle" {
    var tp: TernaryPlot = .{
        .title = "Dough Ratio",
        .apex_a = "Flour",
        .apex_b = "Water",
        .apex_c = "Fat",
        .points = &.{
            .{ .label = "Brioche", .a = 50, .b = 22, .c = 28 },
            .{ .label = "Baguette", .a = 60, .b = 39, .c = 1 },
            .{ .label = "Tart", .a = 55, .b = 12, .c = 33 },
        },
    };
    const norm = TernaryPlot.normalized(tp.points[0]);
    try testing.expectApproxEqAbs(@as(f64, 1.0), norm[0] + norm[1] + norm[2], 1e-6);
    try testing.expect(tp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), tp.selected);
    try testing.expect(tp.handleMouse(.{ .col = 5, .row = 3, .button = .left, .action = .press }, .init(0, 0, 36, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 36, 8));
    defer buf.deinit();
    tp.render(.init(0, 0, 36, 8), &buf);
    try expectRender(testing.allocator, 0, 0, tp, "");
    try expectRender(testing.allocator, 1, 1, TernaryPlot{}, "N");
}
