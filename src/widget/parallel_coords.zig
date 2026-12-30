//! `ParallelCoords`: multi-attribute records plotted across normalized vertical
//! axes with Braille polylines, axis focus, and record selection.

const canvas = @import("canvas.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ParallelAxis = struct {
    label: []const u8,
    min: f64 = 0,
    max: f64 = 1,
};

pub const ParallelRecord = struct {
    name: []const u8,
    values: []const f64,
};

pub const ParallelCoords = struct {
    title: []const u8 = "Parallel",
    axes: []const ParallelAxis = &.{},
    records: []const ParallelRecord = &.{},
    selected: usize = 0,
    active_axis: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No parallel axes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    line_info_style: Style = Style.default.withFg(.blue),
    highlight_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    axis_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e12, 1e12) else 0;
    }

    fn normValue(axis: ParallelAxis, raw: f64) f64 {
        const lo = clean(axis.min);
        const hi = clean(axis.max);
        const span = hi - lo;
        if (@abs(span) < 1e-9) return 0.5;
        return std.math.clamp((clean(raw) - lo) / span, 0, 1);
    }

    pub fn handleKey(self: *ParallelCoords, key: Key) bool {
        if (!self.focused or self.axes.len == 0) return false;
        const ax = @min(self.active_axis, self.axes.len - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.active_axis = ax -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.active_axis = @min(ax + 1, self.axes.len - 1);
            return true;
        }
        if (self.records.len > 0) {
            const sel = @min(self.selected, self.records.len - 1);
            if (key.is(.up) or key.matches('k', .{})) {
                self.selected = sel -| 1;
                return true;
            }
            if (key.is(.down) or key.matches('j', .{})) {
                self.selected = @min(sel + 1, self.records.len - 1);
                return true;
            }
        }
        return false;
    }

    pub fn handleMouse(self: *ParallelCoords, event: MouseEvent, area: Rect) bool {
        if (self.axes.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up and self.records.len > 0) {
            self.selected = @min(self.selected, self.records.len - 1) -| 1;
            return true;
        }
        if (event.action == .scroll_down and self.records.len > 0) {
            self.selected = @min(@min(self.selected, self.records.len - 1) + 1, self.records.len - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const rel = event.col - area.x;
            self.active_axis = @min((@as(usize, rel) * self.axes.len) / @as(usize, area.width), self.axes.len - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ParallelCoords, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.axes.len < 2 or self.records.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const n_axes = @min(self.axes.len, 16);
        const sel = @min(self.selected, self.records.len - 1);
        const ax_sel = @min(self.active_axis, n_axes - 1);
        const rec_sel = self.records[sel];

        const has_hdr = self.show_header and area.height > 2;
        if (has_hdr) {
            const aval: f64 = if (ax_sel < rec_sel.values.len) clean(rec_sel.values[ax_sel]) else 0;
            var vbuf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} · {s}={s}",
                .{ rec_sel.name, self.axes[ax_sel].label, format.compact(aval, &vbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const has_labels = area.height >= 3 + @as(u16, @intFromBool(has_hdr));
        const plot_y = area.y + @as(u16, @intFromBool(has_hdr));
        const plot_h = area.height -| @as(u16, @intFromBool(has_hdr)) -| @as(u16, @intFromBool(has_labels));
        const plot: Rect = .init(area.x, plot_y, area.width, plot_h);
        if (plot.isEmpty()) return;

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ 0, @floatFromInt(n_axes - 1) };
        dots.y_bounds = .{ 0, 1 };

        // Draw non-selected records first, then selected record on top.
        for (self.records, 0..) |rec, ri| {
            if (ri == sel) continue;
            dots.style = self.line_info_style.over(self.style);
            for (0..n_axes - 1) |ai| {
                const v0 = if (ai < rec.values.len) normValue(self.axes[ai], rec.values[ai]) else 0.5;
                const v1 = if (ai + 1 < rec.values.len) normValue(self.axes[ai + 1], rec.values[ai + 1]) else 0.5;
                dots.line(@floatFromInt(ai), v0, @floatFromInt(ai + 1), v1);
            }
        }
        dots.style = self.highlight_warning_style.over(self.style);
        for (0..n_axes - 1) |ai| {
            const v0 = if (ai < rec_sel.values.len) normValue(self.axes[ai], rec_sel.values[ai]) else 0.5;
            const v1 = if (ai + 1 < rec_sel.values.len) normValue(self.axes[ai + 1], rec_sel.values[ai + 1]) else 0.5;
            dots.line(@floatFromInt(ai), v0, @floatFromInt(ai + 1), v1);
        }

        // Overlay crisp vertical axis stems and labels.
        for (0..n_axes) |ai| {
            const col_off: u16 = @intCast((ai * @as(usize, plot.width - 1)) / (n_axes - 1));
            const cx = plot.x + col_off;
            const is_ax = self.focused and ai == ax_sel;
            const stem_st = if (is_ax) self.axis_accent_style.over(self.style) else self.axis_style.over(self.style);
            var ry: u16 = plot.y;
            while (ry < plot.bottom()) : (ry += 1) {
                _ = buf.setCell(cx, ry, "│", stem_st);
            }
            if (ai < rec_sel.values.len) {
                const nv = normValue(self.axes[ai], rec_sel.values[ai]);
                const my_off: u16 = @intFromFloat(@round((1.0 - nv) * @as(f64, @floatFromInt(plot.height - 1))));
                _ = buf.setCell(cx, plot.y + @min(my_off, plot.height - 1), "◆", self.highlight_warning_style.over(self.style));
            }
            if (has_labels) {
                const lbl = self.axes[ai].label;
                const lw = @min(text.width(lbl), plot.width);
                const start_x = @max(area.x, @min(cx -| (lw / 2), area.right() -| lw));
                rows.cut(.init(start_x, area.bottom() - 1, area.right() - start_x, 1), lbl, stem_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "parallel coords plots polylines across vertical axes and switches axis and record" {
    var pc: ParallelCoords = .{
        .title = "Broths",
        .axes = &.{
            .{ .label = "Salt", .min = 0, .max = 10 },
            .{ .label = "Fat", .min = 0, .max = 10 },
            .{ .label = "Heat", .min = 0, .max = 10 },
        },
        .records = &.{
            .{ .name = "Shoyu", .values = &.{ 8, 3, 2 } },
            .{ .name = "Tonkotsu", .values = &.{ 6, 9, 4 } },
        },
        .selected = 0,
        .active_axis = 1,
    };
    try testing.expect(pc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pc.selected);
    try testing.expect(pc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 2), pc.active_axis);
    try expectRender(testing.allocator, 0, 0, pc, "");
    try expectRender(testing.allocator, 1, 1, ParallelCoords{}, "N");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 28, 6));
    defer buf.deinit();
    pc.render(.init(0, 0, 28, 6), &buf);
    try testing.expect(pc.handleMouse(.{ .col = 0, .row = 2, .button = .left, .action = .press }, .init(0, 0, 28, 6)));
    try testing.expectEqual(@as(usize, 0), pc.active_axis);
}
