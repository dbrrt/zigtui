//! `ErrorBarChart`: point estimates with asymmetric confidence intervals or
//! standard-deviation whiskers and an optional reference baseline.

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

pub const ErrorBarItem = struct {
    label: []const u8,
    estimate: f64,
    low: f64,
    high: f64,
};

pub const ErrorBarChart = struct {
    title: []const u8 = "Error Bars",
    items: []const ErrorBarItem = &.{},
    baseline: ?f64 = null,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No estimates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    whisker_accent_style: Style = Style.default.withFg(.cyan),
    above_success_style: Style = Style.default.withFg(.green).withBold(),
    below_danger_style: Style = Style.default.withFg(.red).withBold(),
    point_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e11, 1e11) else 0;
    }

    fn bodyArea(self: ErrorBarChart, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *ErrorBarChart, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        return rows.handleKey(self, key, self.items.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *ErrorBarChart, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        return rows.handleMouse(self, event, self.bodyArea(area), self.items.len) != .none;
    }

    pub fn render(self: ErrorBarChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.items.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var lo = clean(self.items[0].low);
        var hi = clean(self.items[0].high);
        if (self.baseline) |b| {
            const cb = clean(b);
            lo = @min(lo, cb);
            hi = @max(hi, cb);
        }
        for (self.items) |it| {
            const l = clean(it.low);
            const e = clean(it.estimate);
            const h = clean(it.high);
            lo = @min(lo, @min(l, @min(e, h)));
            hi = @max(hi, @max(l, @max(e, h)));
        }
        const span = if (hi - lo > 1e-6) hi - lo else 1.0;

        const sel = @min(self.selected, self.items.len - 1);
        const sit = self.items[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var ebuf: [24]u8 = undefined;
            var lbuf: [24]u8 = undefined;
            var hbuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {s} [{s}..{s}]",
                .{
                    sit.label,
                    format.compact(clean(sit.estimate), &ebuf),
                    format.compact(clean(sit.low), &lbuf),
                    format.compact(clean(sit.high), &hbuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        const label_w: u16 = if (body.width >= 16) @min(10, body.width / 3) else 0;
        const lane_w = body.width - label_w;
        if (lane_w == 0) return;
        const lx = body.x + label_w;
        const w_max: f64 = @floatFromInt(lane_w - 1);

        const colOf = struct {
            fn at(v: f64, lo_v: f64, span_v: f64, base_x: u16, wm: f64) u16 {
                const n = std.math.clamp((v - lo_v) / span_v, 0, 1);
                return base_x + @as(u16, @intFromFloat(@round(n * wm)));
            }
        }.at;

        const base_col: ?u16 = if (self.baseline) |b| colOf(clean(b), lo, span, lx, w_max) else null;

        var it_vis = rows.visible(self, self.items.len, body);
        while (it_vis.next()) |row| {
            const item = self.items[row.index];
            const is_sel = row.index == sel and self.focused;
            if (label_w > 0) {
                const lbl_st = if (is_sel) self.selected_style.over(self.style) else meta;
                rows.cut(.init(row.rect.x, row.rect.y, label_w -| 1, 1), item.label, lbl_st, buf);
            }

            if (base_col) |bc| {
                _ = buf.setCell(bc, row.rect.y, "┊", self.axis_style.over(self.style));
            }

            const c_lo = colOf(clean(item.low), lo, span, lx, w_max);
            const c_hi = colOf(clean(item.high), lo, span, lx, w_max);
            const c_est = colOf(clean(item.estimate), lo, span, lx, w_max);
            const x0 = @min(c_lo, c_hi);
            const x1 = @max(c_lo, c_hi);

            const bar_st = if (self.baseline) |b| blk: {
                const cb = clean(b);
                if (@min(clean(item.low), clean(item.high)) > cb)
                    break :blk self.above_success_style.over(self.style);
                if (@max(clean(item.low), clean(item.high)) < cb)
                    break :blk self.below_danger_style.over(self.style);
                break :blk self.whisker_accent_style.over(self.style);
            } else self.whisker_accent_style.over(self.style);

            var cx = x0;
            while (cx <= x1) : (cx += 1) {
                _ = buf.setCell(cx, row.rect.y, "━", bar_st);
            }
            if (x1 > x0) {
                _ = buf.setCell(x0, row.rect.y, "├", bar_st);
                _ = buf.setCell(x1, row.rect.y, "┤", bar_st);
            }
            const pt_st = if (is_sel) self.selected_style.over(self.style) else self.point_warning_style.over(self.style);
            _ = buf.setCell(c_est, row.rect.y, if (is_sel) "◆" else "●", pt_st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "error bar chart renders asymmetric confidence whiskers and baseline" {
    var eb: ErrorBarChart = .{
        .title = "Lift (95% CI)",
        .baseline = 0,
        .items = &.{
            .{ .label = "Combo A", .estimate = 4.0, .low = 1.5, .high = 6.5 },
            .{ .label = "Combo B", .estimate = -2.0, .low = -5.0, .high = -0.5 },
            .{ .label = "Combo C", .estimate = 0.5, .low = -1.5, .high = 3.0 },
        },
    };
    const area: Rect = .init(0, 0, 32, 4);
    try testing.expect(eb.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), eb.selected);
    try testing.expect(eb.handleMouse(.{ .col = 2, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), eb.selected);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    eb.render(area, &buf);
    try expectRender(testing.allocator, 0, 0, eb, "");
    try expectRender(testing.allocator, 1, 1, ErrorBarChart{}, "N");
}
