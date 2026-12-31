//! `PackfileStats`: `.git/objects/pack` analyzer charting loose vs packed
//! objects, delta chain depths, and `git gc` savings estimate.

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

pub const DeltaDepthBin = struct {
    depth_label: []const u8,
    object_count: u32 = 0,
    share_pct: u8 = 0,
};

pub const PackfileStats = struct {
    title: []const u8 = ".git/objects/pack",
    packed_objects: u32 = 0,
    loose_objects: u32 = 0,
    pack_size_mb: u32 = 0,
    gc_savings_mb: u32 = 0,
    delta_bins: []const DeltaDepthBin = &.{},
    selected: usize = 0,
    gc_requested: bool = false,
    show_gc_estimate: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    packed_success_style: Style = Style.default.withFg(.green).withBold(),
    loose_warning_style: Style = Style.default.withFg(.yellow),
    gc_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    bar_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn packedPct(self: PackfileStats) u8 {
        const tot: u64 = @as(u64, self.packed_objects) +| @as(u64, self.loose_objects);
        if (tot == 0) return 0;
        return @intCast(@min((@as(u64, self.packed_objects) * 100) / tot, 100));
    }

    pub fn takeGc(self: *PackfileStats) bool {
        const g = self.gc_requested;
        self.gc_requested = false;
        return g;
    }

    pub fn handleKey(self: *PackfileStats, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_gc_estimate = !self.show_gc_estimate;
            return true;
        }
        if (key.matches('g', .{}) or key.is(.enter)) {
            self.gc_requested = true;
            return true;
        }
        const n = self.delta_bins.len;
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
        return false;
    }

    pub fn handleMouse(self: *PackfileStats, event: MouseEvent, area: Rect) bool {
        const n = self.delta_bins.len;
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (n > 0) {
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
                const top_rows: u16 = @min(area.height, @as(u16, @intFromBool(self.show_header)) + 1);
                const body = rows.below(area, top_rows);
                if (!body.isEmpty() and body.contains(event.position())) {
                    const vis: usize = body.height;
                    const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                    self.selected = @min(top + (event.row - body.y), n - 1);
                    return true;
                }
            }
        }
        if (event.isLeft(.press)) {
            self.gc_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: PackfileStats, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const pck_st = self.packed_success_style.over(self.style);
        const lse_st = self.loose_warning_style.over(self.style);
        const gc_st = self.gc_accent_style.over(self.style);
        const bar_st = self.bar_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            if (self.show_gc_estimate) {
                hdr = rows.rightFmt(hdr, 6, " (-{d}MB gc)", .{self.gc_savings_mb}, gc_st, buf);
            }
            hdr = rows.rightFmt(hdr, 6, " {d}MB", .{self.pack_size_mb}, pck_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var sr = rows.rowRect(area, cur_y);
            sr = rows.rightFmt(
                sr,
                6,
                " {d} packed / {d} loose",
                .{ self.packed_objects, self.loose_objects },
                if (self.loose_objects > 500) lse_st else pck_st,
                buf,
            );
            const bw: u16 = @min(sr.width, 16);
            const p_pct = self.packedPct();
            const filled: u16 = @intCast((@as(u32, p_pct) * bw) / 100);
            var bx: u16 = 0;
            while (bx < bw) : (bx += 1) {
                _ = buf.setCell(
                    sr.x + bx,
                    sr.y,
                    if (bx < filled) "█" else "▒",
                    if (bx < filled) pck_st else lse_st,
                );
            }
            cur_y += 1;
        }

        const n = self.delta_bins.len;
        if (n == 0 or cur_y >= area.height) return;

        const body = rows.below(area, cur_y);
        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const bin = self.delta_bins[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            const pct: u8 = @min(bin.share_pct, 100);
            rem = rows.rightFmt(rem, 4, " {d:>5} ({d:>2}%)", .{ bin.object_count, pct }, meta, buf);

            var lbuf: [24]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<14} ", .{bin.depth_label}) catch bin.depth_label;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            const bw: u16 = @min(rem.width, 16);
            const filled: u16 = @intCast((@as(u32, pct) * bw) / 100);
            var bx: u16 = 0;
            while (bx < bw) : (bx += 1) {
                _ = buf.setCell(
                    rem.x + bx,
                    y,
                    if (bx < filled) "█" else "░",
                    if (bx < filled) bar_st else trk_st,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "packfile stats computes packed ratio and selects delta depth bins" {
    var ps: PackfileStats = .{
        .packed_objects = 18000,
        .loose_objects = 2000,
        .pack_size_mb = 42,
        .gc_savings_mb = 9,
        .delta_bins = &.{
            .{ .depth_label = "depth 0 (base)", .object_count = 6400, .share_pct = 36 },
            .{ .depth_label = "depth 1..8", .object_count = 11600, .share_pct = 64 },
        },
    };
    try testing.expectEqual(@as(u8, 90), ps.packedPct());
    try testing.expect(ps.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ps.selected);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(ps.takeGc());
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!ps.show_gc_estimate);
    try testing.expect(ps.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ps.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ps.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ps, "");
    try expectRender(testing.allocator, 1, 1, PackfileStats{}, ".");
}
