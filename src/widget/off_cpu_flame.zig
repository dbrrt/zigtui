//! `OffCpuFlame`: blocked/off-CPU wait-time icicle view attributing thread sleep
//! duration to futex contention, disk I/O, socket waits, and scheduler preemption.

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

pub const OffCpuWaitReason = enum {
    futex,
    disk_io,
    socket,
    scheduler,
};

pub const OffCpuSpanRow = struct {
    symbol: []const u8,
    reason: OffCpuWaitReason = .futex,
    depth: u8 = 0,
    start_pct: u8 = 0,
    width_pct: u8 = 100,
    wait_ms: u32 = 0,
};

pub const OffCpuFlame = struct {
    title: []const u8 = "Off-CPU Wait Icicle",
    spans: []const OffCpuSpanRow = &.{},
    selected: usize = 0,
    zoom_requested: ?usize = null,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No off-CPU wait spans",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    futex_danger_style: Style = Style.default.withFg(.red).withBold(),
    disk_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    socket_info_style: Style = Style.default.withFg(.cyan),
    sched_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn reasonTag(r: OffCpuWaitReason) []const u8 {
        return switch (r) {
            .futex => "[FTX] ",
            .disk_io => "[DSK] ",
            .socket => "[NET] ",
            .scheduler => "[SCH] ",
        };
    }

    fn reasonFill(r: OffCpuWaitReason) []const u8 {
        return switch (r) {
            .futex => "█",
            .disk_io => "▓",
            .socket => "▒",
            .scheduler => "░",
        };
    }

    pub fn rootBlockedMs(self: OffCpuFlame) u64 {
        var sum: u64 = 0;
        for (self.spans) |sp| {
            if (sp.depth == 0) sum +|= sp.wait_ms;
        }
        if (sum == 0) {
            for (self.spans) |sp| sum = @max(sum, sp.wait_ms);
        }
        return sum;
    }

    pub fn takeZoom(self: *OffCpuFlame) ?usize {
        const z = self.zoom_requested;
        self.zoom_requested = null;
        return z;
    }

    pub fn handleKey(self: *OffCpuFlame, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.spans.len;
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
        if (key.is(.enter) or key.matches('z', .{})) {
            self.zoom_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *OffCpuFlame, event: MouseEvent, area: Rect) bool {
        const n = self.spans.len;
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
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.zoom_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: OffCpuFlame, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.spans.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ftx_st = self.futex_danger_style.over(self.style);
        const dsk_st = self.disk_warning_style.over(self.style);
        const net_st = self.socket_info_style.over(self.style);
        const sch_st = self.sched_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}ms off-CPU · {d} spans",
                .{ self.rootBlockedMs(), n },
                net_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sp = self.spans[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const r_st = switch (sp.reason) {
                .futex => ftx_st,
                .disk_io => dsk_st,
                .socket => net_st,
                .scheduler => sch_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_durations) {
                rem = rows.rightFmt(rem, 6, " {d:>3}ms", .{sp.wait_ms}, meta, buf);
            }
            rem = rows.left(rem, reasonTag(sp.reason), r_st, buf);
            if (rem.isEmpty()) continue;

            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                _ = buf.setCell(rem.x + cx, y, "·", trk_st);
            }

            const s_pct: u32 = @min(sp.start_pct, 99);
            const w_pct: u32 = @max(@min(sp.width_pct, 100 - s_pct), 1);
            const x0: u16 = @intCast((s_pct * rem.width) / 100);
            var span_w: u16 = @intCast((w_pct * rem.width) / 100);
            if (span_w == 0) span_w = 1;
            if (x0 +| span_w > rem.width) span_w = rem.width -| x0;
            if (span_w == 0) continue;

            const bar_st = if (is_sel) self.selected_style.over(self.style) else r_st;
            const gl = reasonFill(sp.reason);
            var bx: u16 = 0;
            while (bx < span_w) : (bx += 1) {
                _ = buf.setCell(rem.x + x0 + bx, y, gl, bar_st);
            }
            if (span_w >= 3) {
                _ = buf.setCell(rem.x + x0, y, "[", bar_st);
                _ = buf.setCell(rem.x + x0 + span_w - 1, y, "]", bar_st);
                rows.cut(.init(rem.x + x0 + 1, y, span_w - 2, 1), sp.symbol, bar_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "off cpu flame sums root wait duration and zooms selected icicle span" {
    var oc: OffCpuFlame = .{
        .title = "Off-CPU: bistro-worker",
        .spans = &.{
            .{ .symbol = "serveOrder", .reason = .futex, .depth = 0, .start_pct = 0, .width_pct = 100, .wait_ms = 240 },
            .{ .symbol = "futex_wait", .reason = .futex, .depth = 1, .start_pct = 0, .width_pct = 60, .wait_ms = 144 },
            .{ .symbol = "fsyncJournal", .reason = .disk_io, .depth = 1, .start_pct = 60, .width_pct = 40, .wait_ms = 96 },
        },
    };
    try testing.expectEqual(@as(u64, 240), oc.rootBlockedMs());
    try testing.expect(oc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), oc.selected);
    try testing.expect(oc.handleKey(.{ .code = .{ .char = 'z' } }));
    try testing.expectEqual(@as(?usize, 1), oc.takeZoom());
    try testing.expect(oc.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!oc.show_durations);
    try testing.expect(oc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), oc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    oc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, oc, "");
    try expectRender(testing.allocator, 1, 1, OffCpuFlame{}, "N");
}
