//! `LossCurve`: dual training and validation loss plot with best-checkpoint
//! pin, interactive step cursor, and learning-rate schedule strip.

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

pub const LossPoint = struct {
    step: u32,
    train_loss: f64,
    val_loss: f64,
    lr: f64 = 0.0,
};

pub const LossCurve = struct {
    title: []const u8 = "Fine-Tuning Loss",
    points: []const LossPoint = &.{},
    selected: usize = 0,
    show_lr: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No training loss points",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    train_info_style: Style = Style.default.withFg(.cyan),
    val_warning_style: Style = Style.default.withFg(.yellow),
    best_success_style: Style = Style.default.withFg(.green).withBold(),
    lr_accent_style: Style = Style.default.withFg(.magenta),
    axis_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    fn cleanVal(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 999.0) else 0.0;
    }

    pub fn bestValIndex(self: LossCurve) ?usize {
        if (self.points.len == 0) return null;
        var best_i: usize = 0;
        var best_v: f64 = cleanVal(self.points[0].val_loss);
        for (self.points[1..], 1..) |pt, idx| {
            const v = cleanVal(pt.val_loss);
            if (v < best_v) {
                best_v = v;
                best_i = idx;
            }
        }
        return best_i;
    }

    pub fn handleKey(self: *LossCurve, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_lr = !self.show_lr;
            return true;
        }
        const n = self.points.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LossCurve, event: MouseEvent, area: Rect) bool {
        const n = self.points.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const rel_x: usize = event.col - area.x;
            const w: usize = @max(@as(usize, area.width), 1);
            self.selected = @min((rel_x * n) / w, n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: LossCurve, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.points.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const best_i = self.bestValIndex() orelse 0;
        const cur_pt = self.points[sel];
        const tr_st = self.train_info_style.over(self.style);
        const vl_st = self.val_warning_style.over(self.style);
        const bst_st = self.best_success_style.over(self.style);
        const lr_st = self.lr_accent_style.over(self.style);
        const ax_st = self.axis_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var tbuf: [16]u8 = undefined;
            var vbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "s{d} ●tr:{s} ◆vl:{s} ✓@{d}",
                .{
                    cur_pt.step,
                    format.compact(cleanVal(cur_pt.train_loss), &tbuf),
                    format.compact(cleanVal(cur_pt.val_loss), &vbuf),
                    self.points[best_i].step,
                },
                bst_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_lr = self.show_lr and body.height > 2;
        const plot_h: u16 = body.height -| @intFromBool(has_lr);
        const plot_area: Rect = .init(body.x, body.y, body.width, plot_h);

        var min_loss: f64 = cleanVal(self.points[0].train_loss);
        var max_loss: f64 = min_loss;
        var max_lr: f64 = 0.0;
        for (self.points) |pt| {
            const tl = cleanVal(pt.train_loss);
            const vl = cleanVal(pt.val_loss);
            min_loss = @min(min_loss, @min(tl, vl));
            max_loss = @max(max_loss, @max(tl, vl));
            max_lr = @max(max_lr, cleanVal(pt.lr));
        }
        const span = @max(max_loss - min_loss, 0.001);

        if (!plot_area.isEmpty()) {
            const curve_h: u16 = if (plot_area.height > 1) plot_area.height - 1 else 1;
            var col: u16 = 0;
            while (col < plot_area.width) : (col += 1) {
                const idx: usize = @min((@as(usize, col) * n) / @max(@as(usize, plot_area.width), 1), n - 1);
                const pt = self.points[idx];
                const tl_norm = (cleanVal(pt.train_loss) - min_loss) / span;
                const vl_norm = (cleanVal(pt.val_loss) - min_loss) / span;
                const h_max: f64 = @floatFromInt(curve_h -| 1);
                const tr_row: u16 = curve_h - 1 - @min(curve_h - 1, @as(u16, @intFromFloat(@round(tl_norm * h_max))));
                const vl_row: u16 = curve_h - 1 - @min(curve_h - 1, @as(u16, @intFromFloat(@round(vl_norm * h_max))));

                _ = buf.setCell(plot_area.x + col, plot_area.y + tr_row, "●", tr_st);
                if (idx == best_i) {
                    _ = buf.setCell(plot_area.x + col, plot_area.y + vl_row, "✓", bst_st);
                } else {
                    _ = buf.setCell(plot_area.x + col, plot_area.y + vl_row, "◆", vl_st);
                }

                if (plot_area.height > 1) {
                    const is_cur_col = (idx == sel) and self.focused;
                    _ = buf.setCell(
                        plot_area.x + col,
                        plot_area.bottom() - 1,
                        if (is_cur_col) "▲" else "─",
                        if (is_cur_col) self.cursor_style.over(self.style) else ax_st,
                    );
                }
            }
        }

        if (has_lr) {
            var lr_row = rows.rowRect(body, body.height - 1);
            lr_row = rows.left(lr_row, "LR ", lr_st, buf);
            var lbuf: [16]u8 = undefined;
            lr_row = rows.rightFmt(lr_row, 4, " {s}", .{format.compact(cleanVal(cur_pt.lr), &lbuf)}, lr_st, buf);
            const shades = [4][]const u8{ "░", "▒", "▓", "█" };
            const denom = @max(max_lr, 1e-9);
            var c: u16 = 0;
            while (c < lr_row.width) : (c += 1) {
                const idx: usize = @min((@as(usize, c) * n) / @max(@as(usize, lr_row.width), 1), n - 1);
                const ratio = std.math.clamp(cleanVal(self.points[idx].lr) / denom, 0.0, 1.0);
                const s_idx: usize = @min(@as(usize, @intFromFloat(@round(ratio * 3.0))), 3);
                _ = buf.setCell(lr_row.x + c, lr_row.y, shades[s_idx], lr_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "loss curve locates minimum validation checkpoint and scrubs steps" {
    var lc: LossCurve = .{
        .title = "Fine-Tuning Loss",
        .points = &.{
            .{ .step = 100, .train_loss = 2.10, .val_loss = 2.25, .lr = 0.0001 },
            .{ .step = 200, .train_loss = 1.45, .val_loss = 1.52, .lr = 0.0003 },
            .{ .step = 300, .train_loss = 0.98, .val_loss = 1.12, .lr = 0.0002 },
            .{ .step = 400, .train_loss = 0.72, .val_loss = 1.19, .lr = 0.0001 },
        },
    };
    try testing.expectEqual(@as(?usize, 2), lc.bestValIndex());
    try testing.expect(lc.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), lc.selected);
    try testing.expect(lc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!lc.show_lr);
    try testing.expect(lc.handleMouse(.{ .col = 40, .row = 2, .button = .left, .action = .press }, .init(0, 0, 52, 7)));
    try testing.expectEqual(@as(usize, 3), lc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 7));
    defer buf.deinit();
    lc.render(.init(0, 0, 52, 7), &buf);
    try expectRender(testing.allocator, 0, 0, lc, "");
    try expectRender(testing.allocator, 1, 1, LossCurve{}, "N");
}
