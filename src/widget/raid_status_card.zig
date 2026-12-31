//! `RaidStatusCard`: Linux `mdadm` / NVMe RAID array monitor (`/proc/mdstat`)
//! displaying RAID level, `[UU_U]` disk slot map, chunk size, and resync bar.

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

pub const RaidSyncState = enum {
    clean_optimal,
    rebuilding_sync,
    degraded_failed,
};

pub const RaidArrayRow = struct {
    array_name: []const u8,
    raid_level: []const u8 = "raid10",
    slot_bitmap: []const u8 = "[UUUU]",
    chunk_label: []const u8 = "512K",
    sync_pct: u8 = 100,
    state: RaidSyncState = .clean_optimal,
};

pub const RaidStatusCard = struct {
    title: []const u8 = "mdadm Arrays (/proc/mdstat)",
    arrays: []const RaidArrayRow = &.{},
    selected: usize = 0,
    check_requested: ?usize = null,
    show_chunks: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No mdadm RAID arrays active",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    rebuild_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    degraded_danger_style: Style = Style.default.withFg(.red).withBold(),
    level_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn degradedArrayCount(self: RaidStatusCard) usize {
        var count: usize = 0;
        for (self.arrays) |ar| {
            if (ar.state != .clean_optimal) count += 1;
        }
        return count;
    }

    pub fn takeCheck(self: *RaidStatusCard) ?usize {
        const req = self.check_requested;
        self.check_requested = null;
        return req;
    }

    pub fn handleKey(self: *RaidStatusCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_chunks = !self.show_chunks;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.arrays.len;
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
            self.check_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RaidStatusCard, event: MouseEvent, area: Rect) bool {
        const n = self.arrays.len;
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
            if (next == cur) self.check_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RaidStatusCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.arrays.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.clean_success_style.over(self.style);
        const reb_st = self.rebuild_warning_style.over(self.style);
        const deg_st = self.degraded_danger_style.over(self.style);
        const lvl_st = self.level_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const non_opt = self.degradedArrayCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} optimal",
                .{ n -| non_opt, n },
                if (non_opt > 0) reb_st else ok_st,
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
            const ar = self.arrays[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (ar.state) {
                .clean_optimal => ok_st,
                .rebuilding_sync => reb_st,
                .degraded_failed => deg_st,
            };
            const pct: u8 = std.math.clamp(ar.sync_pct, 0, 100);

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}%", .{pct}, st_style, buf);

            if (self.show_bars and rem.width > 16) {
                const bw: u16 = 5;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const filled: u16 = @intCast((@as(usize, pct) * bw + 50) / 100);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) st_style else trk_st,
                    );
                }
            }

            if (self.show_chunks and ar.chunk_label.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s} ", .{ar.chunk_label}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{ar.slot_bitmap}, st_style, buf);
            rem = rows.rightFmt(rem, 6, " ({s})", .{ar.raid_level}, lvl_st, buf);

            rows.cut(
                rem,
                ar.array_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "raid status card counts non-optimal arrays and toggles chunks and bars" {
    var rsc: RaidStatusCard = .{
        .arrays = &.{
            .{ .array_name = "md0", .raid_level = "raid1", .slot_bitmap = "[UU]", .chunk_label = "64K", .sync_pct = 100, .state = .clean_optimal },
            .{ .array_name = "md1", .raid_level = "raid10", .slot_bitmap = "[UU_U]", .chunk_label = "512K", .sync_pct = 64, .state = .rebuilding_sync },
        },
    };
    try testing.expectEqual(@as(usize, 1), rsc.degradedArrayCount());
    try testing.expect(rsc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rsc.selected);
    try testing.expect(rsc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rsc.takeCheck());
    try testing.expect(rsc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!rsc.show_chunks);
    try testing.expect(rsc.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!rsc.show_bars);
    try testing.expect(rsc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rsc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rsc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rsc, "");
    try expectRender(testing.allocator, 1, 1, RaidStatusCard{}, "N");
}
