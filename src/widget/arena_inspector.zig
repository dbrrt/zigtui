//! `ArenaInspector`: arena, slab, and pool allocator strip showing chunk
//! utilization, fragmentation holes, and high-water marks.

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

pub const AllocatorChunkKind = enum {
    arena,
    slab,
    pool,
};

pub const ArenaChunkRow = struct {
    name: []const u8,
    kind: AllocatorChunkKind = .arena,
    used_kb: u32 = 0,
    capacity_kb: u32 = 1,
    frag_holes: u16 = 0,
    high_water_kb: u32 = 0,
};

pub const ArenaInspector = struct {
    title: []const u8 = "Allocator Inspector",
    chunks: []const ArenaChunkRow = &.{},
    selected: usize = 0,
    compact_requested: ?usize = null,
    show_high_water: bool = true,
    show_holes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No allocator chunks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    frag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_danger_style: Style = Style.default.withFg(.red).withBold(),
    hwm_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: AllocatorChunkKind) []const u8 {
        return switch (k) {
            .arena => "[ARN] ",
            .slab => "[SLB] ",
            .pool => "[POL] ",
        };
    }

    pub fn totalUsedKb(self: ArenaInspector) u64 {
        var sum: u64 = 0;
        for (self.chunks) |c| sum +|= c.used_kb;
        return sum;
    }

    pub fn totalCapacityKb(self: ArenaInspector) u64 {
        var sum: u64 = 0;
        for (self.chunks) |c| sum +|= c.capacity_kb;
        return sum;
    }

    pub fn takeCompact(self: *ArenaInspector) ?usize {
        const c = self.compact_requested;
        self.compact_requested = null;
        return c;
    }

    pub fn handleKey(self: *ArenaInspector, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_high_water = !self.show_high_water;
            return true;
        }
        if (key.matches('f', .{})) {
            self.show_holes = !self.show_holes;
            return true;
        }
        const n = self.chunks.len;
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
            self.compact_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ArenaInspector, event: MouseEvent, area: Rect) bool {
        const n = self.chunks.len;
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

    pub fn render(self: ArenaInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.chunks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const frg_st = self.frag_warning_style.over(self.style);
        const ful_st = self.full_danger_style.over(self.style);
        const hwm_st = self.hwm_accent_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d}KB · {d} pools",
                .{ self.totalUsedKb(), self.totalCapacityKb(), n },
                knd_st,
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
            const ch = self.chunks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const cap: u64 = @max(ch.capacity_kb, 1);
            const used: u64 = @min(ch.used_kb, cap);
            const pct: u64 = (used * 100) / cap;
            const c_st = if (pct >= 88) ful_st else if (ch.frag_holes >= 8) frg_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (rem.width > 14) {
                const cells: u16 = 8;
                const slot_w: u16 = cells + 3;
                const bx: u16 = rem.x + rem.width - slot_w;
                _ = buf.setCell(bx, y, " ", self.style);
                _ = buf.setCell(bx + 1, y, "[", trk_st);
                const filled: u16 = @intCast((used * cells) / cap);
                const hwm_clamped: u64 = @min(@max(ch.high_water_kb, ch.used_kb), cap);
                const hwm_cell: u16 = @intCast(@min((hwm_clamped * cells) / @max(cap, 1), cells - 1));
                var bi: u16 = 0;
                while (bi < cells) : (bi += 1) {
                    if (self.show_high_water and ch.high_water_kb > ch.used_kb and bi == hwm_cell) {
                        _ = buf.setCell(bx + 2 + bi, y, "│", hwm_st);
                    } else if (bi < filled) {
                        const is_hole = self.show_holes and ch.frag_holes > 0 and (bi % 3 == 1);
                        _ = buf.setCell(
                            bx + 2 + bi,
                            y,
                            if (is_hole) "▒" else "█",
                            if (is_hole) frg_st else c_st,
                        );
                    } else {
                        _ = buf.setCell(bx + 2 + bi, y, "░", trk_st);
                    }
                }
                _ = buf.setCell(bx + 2 + cells, y, "]", trk_st);
                rem.width -= slot_w;
            }

            if (self.show_high_water) {
                rem = rows.rightFmt(rem, 6, " hw:{d}K", .{ch.high_water_kb}, hwm_st, buf);
            }
            if (self.show_holes) {
                rem = rows.rightFmt(rem, 6, " h:{d}", .{ch.frag_holes}, if (ch.frag_holes > 0) frg_st else meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d}/{d}K", .{ ch.used_kb, ch.capacity_kb }, c_st, buf);

            rem = rows.left(rem, kindBadge(ch.kind), knd_st, buf);
            rows.cut(
                rem,
                ch.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "arena inspector sums allocator usage and toggles high-water and hole views" {
    var ai: ArenaInspector = .{
        .title = "Allocators: bistro",
        .chunks = &.{
            .{ .name = "frame_arena", .kind = .arena, .used_kb = 192, .capacity_kb = 256, .frag_holes = 0, .high_water_kb = 240 },
            .{ .name = "order_slab", .kind = .slab, .used_kb = 420, .capacity_kb = 512, .frag_holes = 14, .high_water_kb = 488 },
        },
    };
    try testing.expectEqual(@as(u64, 612), ai.totalUsedKb());
    try testing.expectEqual(@as(u64, 768), ai.totalCapacityKb());
    try testing.expect(ai.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ai.selected);
    try testing.expect(ai.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expectEqual(@as(?usize, 1), ai.takeCompact());
    try testing.expect(ai.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!ai.show_high_water);
    try testing.expect(ai.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!ai.show_holes);
    try testing.expect(ai.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ai.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ai.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ai, "");
    try expectRender(testing.allocator, 1, 1, ArenaInspector{}, "N");
}
