//! `LsmLevels`: LSM-tree level ladder (`L0`..`L6`) showing SSTable counts,
//! size vs target budget bars, space amplification, and active compactions.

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

pub const LsmLevelRow = struct {
    level_label: []const u8,
    sstable_count: u16 = 4,
    size_mb: u32 = 256,
    budget_mb: u32 = 512,
    compacting: bool = false,
};

pub const LsmLevels = struct {
    engine_title: []const u8 = "LSM Ladder: rocksdb-menu",
    space_amp_x10: u16 = 13,
    l0_stall_files: u16 = 20,
    levels: []const LsmLevelRow = &.{},
    selected: usize = 0,
    compact_requested: ?usize = null,
    show_sstable_counts: bool = true,
    show_budget_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LSM levels initialized",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    within_success_style: Style = Style.default.withFg(.green),
    compact_info_style: Style = Style.default.withFg(.cyan).withBold(),
    over_budget_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stall_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn overBudgetCount(self: LsmLevels) usize {
        var count: usize = 0;
        for (self.levels) |lv| {
            if (lv.size_mb > lv.budget_mb) count += 1;
        }
        return count;
    }

    pub fn totalSstables(self: LsmLevels) u32 {
        var sum: u32 = 0;
        for (self.levels) |lv| sum +|= lv.sstable_count;
        return sum;
    }

    pub fn takeCompact(self: *LsmLevels) ?usize {
        const c = self.compact_requested;
        self.compact_requested = null;
        return c;
    }

    pub fn handleKey(self: *LsmLevels, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_sstable_counts = !self.show_sstable_counts;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_budget_bars = !self.show_budget_bars;
            return true;
        }
        const n = self.levels.len;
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
            self.compact_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LsmLevels, event: MouseEvent, area: Rect) bool {
        const n = self.levels.len;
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
            if (next == cur) self.compact_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LsmLevels, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.levels.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.within_success_style.over(self.style);
        const cmp_st = self.compact_info_style.over(self.style);
        const ovr_st = self.over_budget_warning_style.over(self.style);
        const stl_st = self.stall_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const over = self.overBudgetCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} SST · amp {d}.{d}x",
                .{ self.totalSstables(), self.space_amp_x10 / 10, self.space_amp_x10 % 10 },
                if (over > 0) ovr_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.engine_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lv = self.levels[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_l0_stall = idx == 0 and lv.sstable_count >= self.l0_stall_files;
            const row_st = if (is_l0_stall)
                stl_st
            else if (lv.size_mb > lv.budget_mb)
                ovr_st
            else if (lv.compacting)
                cmp_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}/{d}MB", .{ lv.size_mb, lv.budget_mb }, row_st, buf);
            if (self.show_sstable_counts) {
                rem = rows.rightFmt(rem, 6, " {d}sst", .{lv.sstable_count}, meta, buf);
            }
            if (self.show_budget_bars and rem.width >= 14) {
                const denom: u64 = @max(@as(u64, lv.budget_mb), 1);
                const pct: usize = @intCast(@min((@as(u64, lv.size_mb) * 100) / denom, 100));
                const filled: usize = (pct * 8 + 50) / 100;
                var bbuf: [32]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 8) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) row_st else trk_st, buf);
            }

            const tag = if (is_l0_stall)
                "[!STALL] "
            else if (lv.compacting)
                "[~COMP]  "
            else if (lv.size_mb > lv.budget_mb)
                "[▲OVER]  "
            else
                "[●OK]    ";
            rem = rows.left(rem, tag, row_st, buf);
            rows.cut(
                rem,
                lv.level_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lsm levels sums sstables and flags over budget levels" {
    var ll: LsmLevels = .{
        .levels = &.{
            .{ .level_label = "L0 (memtable flush)", .sstable_count = 12, .size_mb = 192, .budget_mb = 256, .compacting = true },
            .{ .level_label = "L1 (key-sorted)", .sstable_count = 28, .size_mb = 620, .budget_mb = 512 },
        },
    };
    try testing.expectEqual(@as(u32, 40), ll.totalSstables());
    try testing.expectEqual(@as(usize, 1), ll.overBudgetCount());
    try testing.expect(ll.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ll.selected);
    try testing.expect(ll.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ll.takeCompact());
    try testing.expect(ll.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ll.show_sstable_counts);
    try testing.expect(ll.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ll.show_budget_bars);
    try testing.expect(ll.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ll.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ll.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ll, "");
    try expectRender(testing.allocator, 1, 1, LsmLevels{}, "N");
}
