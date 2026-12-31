//! `EbpfPrograms`: attached eBPF programs and BPF maps table (`bpftool prog`)
//! displaying hook point (`XDP`/`tc`/`kprobe`/`tracepoint`), JIT bytes, and map fill.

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

pub const EbpfHookKind = enum {
    xdp_drv,
    tc_clsact,
    kprobe,
    tracepoint,
};

pub const EbpfProgramRow = struct {
    prog_id: u32 = 1,
    prog_name: []const u8,
    hook: EbpfHookKind = .xdp_drv,
    attach_target: []const u8 = "eth0",
    jit_bytes: u32 = 1024,
    map_fill_pct: u8 = 25,
};

pub const EbpfPrograms = struct {
    title: []const u8 = "eBPF Programs (bpftool JIT)",
    programs: []const EbpfProgramRow = &.{},
    selected: usize = 0,
    dump_requested: ?usize = null,
    show_jit_bytes: bool = true,
    show_map_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No eBPF programs attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    high_map_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_map_danger_style: Style = Style.default.withFg(.red).withBold(),
    hook_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    jit_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hookBadge(hk: EbpfHookKind) []const u8 {
        return switch (hk) {
            .xdp_drv => "XDP  ",
            .tc_clsact => "TC   ",
            .kprobe => "KPRB ",
            .tracepoint => "TRCPT",
        };
    }

    pub fn totalJitBytes(self: EbpfPrograms) u64 {
        var sum: u64 = 0;
        for (self.programs) |pr| {
            sum +|= pr.jit_bytes;
        }
        return sum;
    }

    pub fn takeDump(self: *EbpfPrograms) ?usize {
        const req = self.dump_requested;
        self.dump_requested = null;
        return req;
    }

    pub fn handleKey(self: *EbpfPrograms, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_jit_bytes = !self.show_jit_bytes;
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_map_bars = !self.show_map_bars;
            return true;
        }
        const n = self.programs.len;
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
        if (key.is(.enter)) {
            self.dump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EbpfPrograms, event: MouseEvent, area: Rect) bool {
        const n = self.programs.len;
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
            if (next == cur) self.dump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: EbpfPrograms, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.programs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const wrn_st = self.high_map_warning_style.over(self.style);
        const bad_st = self.full_map_danger_style.over(self.style);
        const hk_st = self.hook_accent_style.over(self.style);
        const jit_st = self.jit_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} progs | {d}B", .{ n, self.totalJitBytes() }, ok_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pr = self.programs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const fill_pct: u8 = std.math.clamp(pr.map_fill_pct, 0, 100);
            const map_st = if (fill_pct >= 90) bad_st else if (fill_pct >= 70) wrn_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}%", .{fill_pct}, map_st, buf);

            if (self.show_map_bars and rem.width > 16) {
                const bw: u16 = 4;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const filled: u16 = @intCast((@as(usize, fill_pct) * bw + 50) / 100);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) map_st else trk_st,
                    );
                }
            }

            if (self.show_jit_bytes) {
                rem = rows.rightFmt(rem, 6, " {d}B ", .{pr.jit_bytes}, jit_st, buf);
            }

            rem = rows.left(rem, hookBadge(pr.hook), hk_st, buf);
            var nbuf: [48]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "#{d} {s}@{s}", .{ pr.prog_id, pr.prog_name, pr.attach_target }) catch pr.prog_name;
            rows.cut(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ebpf programs sums jit bytes and toggles jit size and map bars" {
    var eb: EbpfPrograms = .{
        .programs = &.{
            .{ .prog_id = 41, .prog_name = "xdp_ddos_drop", .hook = .xdp_drv, .attach_target = "eth0", .jit_bytes = 2480, .map_fill_pct = 32 },
            .{ .prog_id = 58, .prog_name = "pg_lat_hist", .hook = .kprobe, .attach_target = "tcp_sendmsg", .jit_bytes = 1640, .map_fill_pct = 92 },
        },
    };
    try testing.expectEqual(@as(u64, 4120), eb.totalJitBytes());
    try testing.expect(eb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), eb.selected);
    try testing.expect(eb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), eb.takeDump());
    try testing.expect(eb.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!eb.show_jit_bytes);
    try testing.expect(eb.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!eb.show_map_bars);
    try testing.expect(eb.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), eb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    eb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, eb, "");
    try expectRender(testing.allocator, 1, 1, EbpfPrograms{}, "N");
}
