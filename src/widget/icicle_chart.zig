//! `IcicleChart`: top-down rectangular partition tree showing hierarchical
//! size breakdowns across depth levels.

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

pub const IcicleNode = struct {
    label: []const u8,
    value: f64,
    depth: u8 = 0,
};

pub const IcicleChart = struct {
    nodes: []const IcicleNode = &.{},
    show_values: bool = true,
    selected: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No hierarchy data",
    focused: bool = true,
    style: Style = .{},
    root_header_style: Style = Style.default.withBold(),
    level1_accent_style: Style = Style.default.withFg(.cyan),
    level2_success_style: Style = Style.default.withFg(.green),
    level3_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Node index chosen with Enter, once.
    pub fn takePicked(self: *IcicleChart) ?usize {
        return rows.take(&self.picked);
    }

    fn cleanVal(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) v else 0;
    }

    const Span = struct { start: f64, end: f64 };

    fn nodeSpan(self: IcicleChart, idx: usize) Span {
        const node = self.nodes[idx];
        var parent_idx: ?usize = null;
        var i = idx;
        while (i > 0) {
            i -= 1;
            if (self.nodes[i].depth < node.depth) {
                parent_idx = i;
                break;
            }
        }

        const parent_span: Span = if (parent_idx) |p| self.nodeSpan(p) else .{ .start = 0, .end = 1 };
        const scan_from: usize = if (parent_idx) |p| p + 1 else 0;
        const parent_depth: i16 = if (parent_idx) |p| self.nodes[p].depth else -1;

        var sib_total: f64 = 0;
        var before: f64 = 0;
        var k = scan_from;
        while (k < self.nodes.len) : (k += 1) {
            const cand = self.nodes[k];
            if (@as(i16, cand.depth) <= parent_depth) break;
            if (cand.depth == node.depth) {
                // Ensure `cand` belongs to the same nearest ancestor `< k` with depth < node.depth.
                var cand_parent: ?usize = null;
                var back = k;
                while (back > 0) {
                    back -= 1;
                    if (self.nodes[back].depth < node.depth) {
                        cand_parent = back;
                        break;
                    }
                }
                if (cand_parent == parent_idx) {
                    const v = cleanVal(cand.value);
                    if (k < idx) before += v;
                    sib_total += v;
                }
            }
        }

        if (!(sib_total > 0) or !std.math.isFinite(sib_total)) return .{ .start = parent_span.start, .end = parent_span.start };
        const width = parent_span.end - parent_span.start;
        const s = parent_span.start + width * std.math.clamp(before / sib_total, 0, 1);
        const e = parent_span.start + width * std.math.clamp((before + cleanVal(node.value)) / sib_total, 0, 1);
        return .{ .start = s, .end = @max(s, e) };
    }

    pub fn handleKey(self: *IcicleChart, key: Key) bool {
        const n = self.nodes.len;
        if (!self.focused or n == 0) return false;
        self.selected = @min(self.selected, n - 1);

        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            if (self.selected > 0) self.selected -= 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            if (self.selected + 1 < n) self.selected += 1;
            return true;
        }
        if (key.is(.enter)) {
            self.picked = self.selected;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IcicleChart, event: MouseEvent, area: Rect) bool {
        if (self.nodes.len == 0 or area.isEmpty() or !area.contains(.{ .x = event.col, .y = event.row })) return false;
        if (event.action != .press or event.button != .left) return false;

        const max_d = self.maxDepth();
        const levels: u16 = @as(u16, max_d) +| 1;
        const band_h: u16 = @max(@as(u16, 1), area.height / @max(levels, 1));
        const rel_y = event.row - area.y;
        const clicked_depth = rel_y / band_h;

        for (self.nodes, 0..) |node, idx| {
            if (node.depth != clicked_depth) continue;
            const span = self.nodeSpan(idx);
            const x0 = area.x + @as(u16, @intFromFloat(@round(span.start * @as(f64, @floatFromInt(area.width)))));
            const x1 = area.x + @as(u16, @intFromFloat(@round(span.end * @as(f64, @floatFromInt(area.width)))));
            if (event.col >= x0 and event.col < x1) {
                self.selected = idx;
                if (event.clicks == 2) self.picked = idx;
                return true;
            }
        }
        return false;
    }

    fn maxDepth(self: IcicleChart) u8 {
        var d: u8 = 0;
        for (self.nodes) |node| d = @max(d, @min(node.depth, 15));
        return d;
    }

    pub fn render(self: IcicleChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.nodes.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const max_d = self.maxDepth();
        const levels: u16 = @as(u16, max_d) +| 1;
        const band_h: u16 = @max(@as(u16, 1), area.height / @max(levels, 1));
        const cur = @min(self.selected, self.nodes.len - 1);
        const w_f: f64 = @floatFromInt(area.width);

        for (self.nodes, 0..) |node, idx| {
            const d = @min(node.depth, 15);
            const y_top = area.y +| (@as(u16, d) *| band_h);
            if (y_top >= area.bottom()) continue;
            const h = @min(band_h, area.bottom() - y_top);

            const span = self.nodeSpan(idx);
            const x0 = area.x + @min(area.width, @as(u16, @intFromFloat(@round(span.start * w_f))));
            const x1 = area.x + @min(area.width, @as(u16, @intFromFloat(@round(span.end * w_f))));
            if (x1 <= x0) continue;

            const box: Rect = .init(x0, y_top, x1 - x0, h);
            const is_sel = self.focused and idx == cur;
            const level_st = switch (d % 4) {
                0 => self.root_header_style.over(self.style),
                1 => self.level1_accent_style.over(self.style),
                2 => self.level2_success_style.over(self.style),
                else => self.level3_warning_style.over(self.style),
            };
            const cell_st = if (is_sel) self.selected_style.over(self.style) else level_st;
            const wall_st = if (is_sel) cell_st else self.meta_style.over(self.style);

            buf.fill(box, " ", cell_st);
            var row: u16 = 0;
            while (row < box.height) : (row += 1) {
                const ry = box.y + row;
                const left_glyph: []const u8 = if (is_sel and row == 0) "▸" else "│";
                _ = buf.setString(box.x, ry, left_glyph, 1, if (is_sel) cell_st else wall_st);
                if (box.right() == area.right() and box.width >= 2) {
                    _ = buf.setString(box.right() - 1, ry, "│", 1, wall_st);
                }
            }

            const right_pad: u16 = if (box.right() == area.right() and box.width >= 2) 1 else 0;
            if (box.width > 1 + right_pad) {
                const inner: Rect = .init(box.x + 1, box.y, box.width - 1 - right_pad, 1);
                if (self.show_values) {
                    var v_buf: [32]u8 = undefined;
                    var text_buf: [96]u8 = undefined;
                    const v_str = format.compact(cleanVal(node.value), &v_buf);
                    const combined = std.fmt.bufPrint(&text_buf, "{s} {s}", .{ node.label, v_str }) catch node.label;
                    rows.cut(inner, combined, cell_st, buf);
                } else {
                    rows.cut(inner, node.label, cell_st, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "icicle chart partitions depth rows proportionally" {
    var chart: IcicleChart = .{
        .focused = false,
        .nodes = &.{
            .{ .label = "menu", .value = 100, .depth = 0 },
            .{ .label = "ramen", .value = 60, .depth = 1 },
            .{ .label = "tonkotsu", .value = 36, .depth = 2 },
            .{ .label = "miso", .value = 24, .depth = 2 },
            .{ .label = "sides", .value = 40, .depth = 1 },
            .{ .label = "gyoza", .value = 40, .depth = 2 },
        },
    };
    try expectRender(
        testing.allocator,
        40,
        3,
        chart,
        \\│menu 100                              │
        \\│ramen 60               │sides 40      │
        \\│tonkotsu 36  │miso 24  │gyoza 40      │
        ,
    );
    chart.focused = true;
    try testing.expect(chart.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(usize, 0), chart.takePicked().?);
    try expectRender(testing.allocator, 0, 0, chart, "");
    try expectRender(testing.allocator, 1, 1, IcicleChart{}, "N");
}
