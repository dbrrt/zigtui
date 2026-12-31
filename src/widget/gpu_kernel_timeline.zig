//! `GpuKernelTimeline`: compute stream and queue waterfall showing kernel
//! launches, host-device DMA transfers, barriers, and SM occupancy `%`.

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

pub const GpuEventKind = enum {
    kernel,
    h2d_copy,
    d2h_copy,
    barrier,
};

pub const GpuStreamEvent = struct {
    stream_name: []const u8,
    label: []const u8,
    kind: GpuEventKind = .kernel,
    start_us: u32 = 0,
    duration_us: u32 = 1,
    occupancy_pct: u8 = 0,
};

pub const GpuKernelTimeline = struct {
    device_name: []const u8 = "GPU0 Compute Streams",
    window_us: u32 = 1000,
    events: []const GpuStreamEvent = &.{},
    selected: usize = 0,
    profile_requested: ?usize = null,
    show_occupancy: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GPU stream events",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    kernel_success_style: Style = Style.default.withFg(.green).withBold(),
    h2d_info_style: Style = Style.default.withFg(.cyan),
    d2h_accent_style: Style = Style.default.withFg(.magenta),
    barrier_warning_style: Style = Style.default.withFg(.yellow),
    low_occ_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: GpuEventKind) []const u8 {
        return switch (k) {
            .kernel => "[KRN] ",
            .h2d_copy => "[H2D] ",
            .d2h_copy => "[D2H] ",
            .barrier => "[BAR] ",
        };
    }

    fn kindGlyph(k: GpuEventKind) []const u8 {
        return switch (k) {
            .kernel => "█",
            .h2d_copy => "▸",
            .d2h_copy => "◂",
            .barrier => "┼",
        };
    }

    pub fn kernelCount(self: GpuKernelTimeline) usize {
        var count: usize = 0;
        for (self.events) |ev| {
            if (ev.kind == .kernel) count += 1;
        }
        return count;
    }

    pub fn takeProfile(self: *GpuKernelTimeline) ?usize {
        const p = self.profile_requested;
        self.profile_requested = null;
        return p;
    }

    pub fn handleKey(self: *GpuKernelTimeline, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_occupancy = !self.show_occupancy;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.events.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.profile_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *GpuKernelTimeline, event: MouseEvent, area: Rect) bool {
        const n = self.events.len;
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
            if (next == cur) self.profile_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: GpuKernelTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const krn_st = self.kernel_success_style.over(self.style);
        const h2d_st = self.h2d_info_style.over(self.style);
        const d2h_st = self.d2h_accent_style.over(self.style);
        const bar_st = self.barrier_warning_style.over(self.style);
        const low_st = self.low_occ_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var span_us: u64 = @max(self.window_us, 1);
        for (self.events) |ev| {
            const end_t: u64 = @as(u64, ev.start_us) +| ev.duration_us;
            if (end_t > span_us) span_us = end_t;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}us · {d} kernels",
                .{ span_us, self.kernelCount() },
                h2d_st,
                buf,
            );
            rows.cut(hdr, self.device_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ev = self.events[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (ev.kind) {
                .kernel => krn_st,
                .h2d_copy => h2d_st,
                .d2h_copy => d2h_st,
                .barrier => bar_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_occupancy) {
                const occ: u8 = @min(ev.occupancy_pct, 100);
                const ost = if (ev.kind == .kernel and occ < 40) low_st else meta;
                rem = rows.rightFmt(rem, 6, " {d:>2}%oc", .{occ}, ost, buf);
            }
            if (self.show_durations) {
                rem = rows.rightFmt(rem, 6, " {d:>3}us", .{ev.duration_us}, meta, buf);
            }

            var sbuf: [12]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s:<3} ", .{ev.stream_name}) catch ev.stream_name;
            rem = rows.left(rem, stxt, meta, buf);
            rem = rows.left(rem, kindTag(ev.kind), k_st, buf);

            var lbuf: [18]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<10} ", .{ev.label}) catch ev.label;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width < 3) continue;
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                _ = buf.setCell(rem.x + cx, y, "·", trk_st);
            }
            const x0: u16 = @intCast(@min((@as(u64, ev.start_us) * rem.width) / span_us, rem.width - 1));
            const end_t: u64 = @min(@as(u64, ev.start_us) +| ev.duration_us, span_us);
            var x1: u16 = @intCast((end_t * rem.width) / span_us);
            if (x1 <= x0) x1 = x0 + 1;
            const gl = kindGlyph(ev.kind);
            var px: u16 = x0;
            while (px < x1 and px < rem.width) : (px += 1) {
                _ = buf.setCell(rem.x + px, y, gl, k_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "gpu kernel timeline counts kernel launches and toggles occupancy and durations" {
    var gpu: GpuKernelTimeline = .{
        .device_name = "GPU0: sauce-oven",
        .window_us = 800,
        .events = &.{
            .{ .stream_name = "s0", .label = "h2d_brix", .kind = .h2d_copy, .start_us = 0, .duration_us = 140, .occupancy_pct = 0 },
            .{ .stream_name = "s0", .label = "whiskF32", .kind = .kernel, .start_us = 140, .duration_us = 480, .occupancy_pct = 86 },
        },
    };
    try testing.expectEqual(@as(usize, 1), gpu.kernelCount());
    try testing.expect(gpu.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gpu.selected);
    try testing.expect(gpu.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), gpu.takeProfile());
    try testing.expect(gpu.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!gpu.show_occupancy);
    try testing.expect(gpu.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!gpu.show_durations);
    try testing.expect(gpu.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), gpu.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    gpu.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, gpu, "");
    try expectRender(testing.allocator, 1, 1, GpuKernelTimeline{}, "N");
}
