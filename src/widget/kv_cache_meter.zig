//! `KvCacheMeter`: paged-attention KV block utilization bar displaying
//! prefix-cached vs active sequence blocks, preempted requests, and hit rate.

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

pub const KvCacheMeter = struct {
    title: []const u8 = "Paged KV Cache",
    used_blocks: u32 = 0,
    cached_prefix_blocks: u32 = 0,
    total_blocks: u32 = 1024,
    active_sequences: u16 = 0,
    preempted_requests: u16 = 0,
    prefix_hit_rate: f64 = 0.0,
    show_stats: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    prefix_success_style: Style = Style.default.withFg(.green).withBold(),
    pressure_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    preempt_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanRate(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn utilizationPct(self: KvCacheMeter) u32 {
        const cap: u64 = @max(@as(u64, self.total_blocks), 1);
        const used: u64 = @min(@as(u64, self.used_blocks), cap);
        return @intCast((used * 100) / cap);
    }

    pub fn freeBlocks(self: KvCacheMeter) u32 {
        return self.total_blocks -| self.used_blocks;
    }

    pub fn handleKey(self: *KvCacheMeter, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{}) or key.matches(' ', .{})) {
            self.show_stats = !self.show_stats;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KvCacheMeter, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        self.show_stats = !self.show_stats;
        return true;
    }

    pub fn render(self: KvCacheMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const act_st = self.active_info_style.over(self.style);
        const pfx_st = self.prefix_success_style.over(self.style);
        const warn_st = self.pressure_warning_style.over(self.style);
        const bad_st = self.preempt_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const cap: u32 = @max(self.total_blocks, 1);
        const used: u32 = @min(self.used_blocks, cap);
        const pfx: u32 = @min(self.cached_prefix_blocks, used);
        const pct = self.utilizationPct();

        if (area.height == 1) {
            var line = rows.rowRect(area, 0);
            line = rows.left(
                line,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            var sbuf: [48]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "KV {d}/{d} ({d}%)", .{ used, cap, pct }) catch "KV";
            rows.cut(line, stxt, if (pct >= 90) bad_st else act_st, buf);
            return;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} blk ({d}%)",
                .{ used, cap, pct },
                if (pct >= 90) bad_st else if (pct >= 75) warn_st else pfx_st,
                buf,
            );
            hdr = rows.left(
                hdr,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: segmented block bar [█ prefix][▓ active][░ free]
        const bar_w = body.width;
        const cap_f: f64 = @floatFromInt(cap);
        const bw_f: f64 = @floatFromInt(bar_w);
        const pfx_cols: u16 = @min(bar_w, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(pfx)) / cap_f) * bw_f))));
        const used_cols: u16 = @min(bar_w, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(used)) / cap_f) * bw_f))));
        var c: u16 = 0;
        while (c < bar_w) : (c += 1) {
            if (c < pfx_cols) {
                _ = buf.setCell(body.x + c, body.y, "█", pfx_st);
            } else if (c < used_cols) {
                _ = buf.setCell(body.x + c, body.y, "▓", act_st);
            } else {
                _ = buf.setCell(body.x + c, body.y, "░", trk_st);
            }
        }

        if (body.height > 1) {
            var leg = rows.rowRect(body, 1);
            leg = rows.left(leg, "█ prefix ", pfx_st, buf);
            leg = rows.left(leg, "▓ active ", act_st, buf);
            var fbuf: [24]u8 = undefined;
            const ftxt = std.fmt.bufPrint(&fbuf, "░ {d} free", .{self.freeBlocks()}) catch "";
            rows.cut(leg, ftxt, meta, buf);
        }

        if (self.show_stats and body.height > 2) {
            var st_row = rows.rowRect(body, 2);
            var hbuf: [16]u8 = undefined;
            const hit_pct = cleanRate(self.prefix_hit_rate) * 100.0;
            st_row = rows.rightFmt(
                st_row,
                4,
                "hit:{s}%",
                .{format.compact(hit_pct, &hbuf)},
                pfx_st,
                buf,
            );
            var seq_buf: [36]u8 = undefined;
            const seq_txt = std.fmt.bufPrint(&seq_buf, "seqs:{d}  ", .{self.active_sequences}) catch "";
            st_row = rows.left(st_row, seq_txt, act_st, buf);

            var pr_buf: [36]u8 = undefined;
            const pr_txt = std.fmt.bufPrint(&pr_buf, "preempt:{d}", .{self.preempted_requests}) catch "";
            rows.cut(
                st_row,
                pr_txt,
                if (self.preempted_requests > 0) bad_st else meta,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "kv cache meter calculates block utilization and toggles sequence stats" {
    var kcm: KvCacheMeter = .{
        .title = "Paged KV Cache",
        .used_blocks = 1536,
        .cached_prefix_blocks = 640,
        .total_blocks = 2048,
        .active_sequences = 28,
        .preempted_requests = 2,
        .prefix_hit_rate = 0.74,
    };
    try testing.expectEqual(@as(u32, 75), kcm.utilizationPct());
    try testing.expectEqual(@as(u32, 512), kcm.freeBlocks());
    try testing.expect(kcm.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!kcm.show_stats);
    try testing.expect(kcm.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 50, 5)));
    try testing.expect(kcm.show_stats);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 5));
    defer buf.deinit();
    kcm.render(.init(0, 0, 50, 5), &buf);
    try expectRender(testing.allocator, 0, 0, kcm, "");
    try expectRender(testing.allocator, 1, 1, kcm, "◆");
}
