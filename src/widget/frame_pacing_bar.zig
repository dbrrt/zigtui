//! `FramePacingBar`: real-time frame budget timeline (`16.6ms` / `8.3ms`)
//! coloring update, layout, render, and terminal flush slices with jank flags.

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

pub const FrameSampleRow = struct {
    frame_no: u32,
    update_us: u32 = 0,
    layout_us: u32 = 0,
    render_us: u32 = 0,
    flush_us: u32 = 0,
};

pub const FramePacingBar = struct {
    title: []const u8 = "Frame Pacing",
    budget_us: u32 = 16667,
    frames: []const FrameSampleRow = &.{},
    selected: usize = 0,
    capture_requested: ?usize = null,
    show_budget_line: bool = true,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No frame timing samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    update_info_style: Style = Style.default.withFg(.cyan),
    layout_accent_style: Style = Style.default.withFg(.magenta),
    render_success_style: Style = Style.default.withFg(.green),
    flush_warning_style: Style = Style.default.withFg(.yellow),
    jank_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn frameTotalUs(f: FrameSampleRow) u64 {
        return @as(u64, f.update_us) +| f.layout_us +| f.render_us +| f.flush_us;
    }

    pub fn droppedCount(self: FramePacingBar) usize {
        const bgt: u64 = @max(self.budget_us, 1);
        var count: usize = 0;
        for (self.frames) |f| {
            if (frameTotalUs(f) > bgt) count += 1;
        }
        return count;
    }

    pub fn takeCapture(self: *FramePacingBar) ?usize {
        const c = self.capture_requested;
        self.capture_requested = null;
        return c;
    }

    pub fn handleKey(self: *FramePacingBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_budget_line = !self.show_budget_line;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_legend = !self.show_legend;
            return true;
        }
        const n = self.frames.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('c', .{})) {
            self.capture_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FramePacingBar, event: MouseEvent, area: Rect) bool {
        const n = self.frames.len;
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
            const has_hdr = self.show_header and area.height > 1;
            const hdr_rows: u16 = @intFromBool(has_hdr);
            const has_leg = self.show_legend and area.height > hdr_rows + 1;
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_leg));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.capture_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FramePacingBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.frames.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const upd_st = self.update_info_style.over(self.style);
        const lay_st = self.layout_accent_style.over(self.style);
        const rnd_st = self.render_success_style.over(self.style);
        const fls_st = self.flush_warning_style.over(self.style);
        const jnk_st = self.jank_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const bgt: u64 = @max(self.budget_us, 1);
        const janks = self.droppedCount();

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            const bgt_tenths: u64 = (bgt + 50) / 100;
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}.{d}ms budget · {d} jank",
                .{ bgt_tenths / 10, bgt_tenths % 10, janks },
                if (janks > 0) jnk_st else rnd_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_legend and cur_y + 1 < area.height) {
            var leg = rows.rowRect(area, cur_y);
            const sf = self.frames[sel];
            leg = rows.rightFmt(
                leg,
                6,
                "u:{d} l:{d} r:{d} f:{d}us",
                .{ sf.update_us, sf.layout_us, sf.render_us, sf.flush_us },
                meta,
                buf,
            );
            leg = rows.left(leg, "█upd ", upd_st, buf);
            leg = rows.left(leg, "▓lay ", lay_st, buf);
            leg = rows.left(leg, "▒rnd ", rnd_st, buf);
            rows.cut(leg, "░fls", fls_st, buf);
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        if (body.isEmpty()) return;

        const scale_max: u64 = @max((bgt *| 3) / 2, 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) cur_y - cur_y + (sel - vis + 1) else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const fr = self.frames[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const tot = frameTotalUs(fr);
            const is_jank = tot > bgt;
            const tenths_ms: u64 = (tot + 50) / 100;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " {d:>2}.{d}ms",
                .{ tenths_ms / 10, tenths_ms % 10 },
                if (is_jank) jnk_st else rnd_st,
                buf,
            );

            var fbuf: [14]u8 = undefined;
            const ftxt = std.fmt.bufPrint(&fbuf, "#{d:<4} ", .{fr.frame_no % 10000}) catch "";
            rem = rows.left(
                rem,
                ftxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(
                rem,
                if (is_jank) "[✕JNK] " else "[✓60f] ",
                if (is_jank) jnk_st else rnd_st,
                buf,
            );

            if (rem.width < 4) continue;
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                _ = buf.setCell(rem.x + cx, y, "·", trk_st);
            }

            const slices = [4]struct { us: u64, gl: []const u8, st: Style }{
                .{ .us = fr.update_us, .gl = "█", .st = upd_st },
                .{ .us = fr.layout_us, .gl = "▓", .st = lay_st },
                .{ .us = fr.render_us, .gl = "▒", .st = rnd_st },
                .{ .us = fr.flush_us, .gl = "░", .st = fls_st },
            };
            var acc_us: u64 = 0;
            var pos_x: u16 = 0;
            for (slices) |sl| {
                if (sl.us == 0 or pos_x >= rem.width) continue;
                acc_us +|= sl.us;
                const clamped_acc: u64 = @min(acc_us, scale_max);
                var end_x: u16 = @intCast((clamped_acc * rem.width) / scale_max);
                if (end_x <= pos_x and pos_x < rem.width) end_x = pos_x + 1;
                while (pos_x < end_x and pos_x < rem.width) : (pos_x += 1) {
                    _ = buf.setCell(rem.x + pos_x, y, sl.gl, sl.st);
                }
            }

            if (self.show_budget_line) {
                const bx: u16 = @intCast(@min((bgt * rem.width) / scale_max, rem.width - 1));
                _ = buf.setCell(rem.x + bx, y, "│", if (is_jank) jnk_st else meta);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "frame pacing bar detects budget jank frames and toggles legend and budget line" {
    var fp: FramePacingBar = .{
        .title = "Frame Pacing: bistro-tui",
        .budget_us = 16667,
        .frames = &.{
            .{ .frame_no = 410, .update_us = 1800, .layout_us = 2200, .render_us = 4100, .flush_us = 2900 },
            .{ .frame_no = 411, .update_us = 5200, .layout_us = 3900, .render_us = 6800, .flush_us = 4100 },
        },
    };
    try testing.expectEqual(@as(usize, 1), fp.droppedCount());
    try testing.expect(fp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fp.selected);
    try testing.expect(fp.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expectEqual(@as(?usize, 1), fp.takeCapture());
    try testing.expect(fp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!fp.show_budget_line);
    try testing.expect(fp.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!fp.show_legend);
    try testing.expect(fp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), fp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    fp.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, fp, "");
    try expectRender(testing.allocator, 1, 1, FramePacingBar{}, "N");
}
