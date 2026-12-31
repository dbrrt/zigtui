//! `BtreePageInspector`: B-tree index/heap 8KiB page layout diagram showing
//! header, line pointers, free-space hole, fillfactor, and tuple keys.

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

pub const PageSlotState = enum {
    live,
    dead,
    high_key,
};

pub const BtreeTupleSlot = struct {
    lp_index: u16,
    key_repr: []const u8,
    ctid_repr: []const u8 = "(42,1)",
    byte_len: u16 = 48,
    state: PageSlotState = .live,
};

pub const BtreePageInspector = struct {
    relation_label: []const u8 = "B-tree: orders_created_idx blk#184",
    page_bytes: u16 = 8192,
    free_hole_bytes: u16 = 2140,
    fillfactor_pct: u8 = 90,
    slots: []const BtreeTupleSlot = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_layout_bar: bool = true,
    show_ctids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty B-tree page",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green),
    dead_danger_style: Style = Style.default.withFg(.red).withBold(),
    hikey_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ptr_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn freeHolePct(self: BtreePageInspector) u8 {
        const tot: u32 = @max(self.page_bytes, 1);
        const free: u32 = @min(self.free_hole_bytes, self.page_bytes);
        return @intCast((free * 100) / tot);
    }

    pub fn deadTupleCount(self: BtreePageInspector) usize {
        var count: usize = 0;
        for (self.slots) |sl| {
            if (sl.state == .dead) count += 1;
        }
        return count;
    }

    pub fn takeJump(self: *BtreePageInspector) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *BtreePageInspector, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_layout_bar = !self.show_layout_bar;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_ctids = !self.show_ctids;
            return true;
        }
        const n = self.slots.len;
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
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BtreePageInspector, event: MouseEvent, area: Rect) bool {
        const n = self.slots.len;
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
            const top_rows: u16 = @as(u16, @intFromBool(self.show_header and area.height > 1)) +
                @as(u16, @intFromBool(self.show_layout_bar and area.height > 2));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BtreePageInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.slots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const liv_st = self.live_success_style.over(self.style);
        const ded_st = self.dead_danger_style.over(self.style);
        const hik_st = self.hikey_warning_style.over(self.style);
        const ptr_st = self.ptr_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var row_off: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, row_off);
            row_off += 1;
            hdr = rows.rightFmt(
                hdr,
                6,
                "ff:{d}% · free:{d}B",
                .{ @min(self.fillfactor_pct, 100), self.free_hole_bytes },
                ptr_st,
                buf,
            );
            rows.cut(hdr, self.relation_label, self.header_style.over(self.style), buf);
        }

        if (self.show_layout_bar and area.height > row_off + 1) {
            var bar = rows.rowRect(area, row_off);
            row_off += 1;
            bar = rows.left(bar, "  [HDR│LP▸", ptr_st, buf);
            bar = rows.right(bar, "◂TUP│SPEC]", 4, liv_st, buf);
            if (bar.width >= 3) {
                const hole_pct = self.freeHolePct();
                const hole_w: u16 = @intCast((@as(u32, bar.width) * hole_pct) / 100);
                const lp_w: u16 = (bar.width - hole_w) / 2;
                var c: u16 = 0;
                while (c < bar.width) : (c += 1) {
                    const is_lp = c < lp_w;
                    const is_hole = c >= lp_w and c < lp_w + hole_w;
                    _ = buf.setCell(
                        bar.x + c,
                        bar.y,
                        if (is_lp) "▒" else if (is_hole) "░" else "█",
                        if (is_lp) ptr_st else if (is_hole) trk_st else liv_st,
                    );
                }
            }
        }

        const body = rows.below(area, row_off);
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sl = self.slots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (sl.state) {
                .live => liv_st,
                .dead => ded_st,
                .high_key => hik_st,
            };
            const s_tag = switch (sl.state) {
                .live => "[LIVE] ",
                .dead => "[DEAD] ",
                .high_key => "[HIKEY]",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}B", .{sl.byte_len}, meta, buf);
            if (self.show_ctids) {
                rem = rows.rightFmt(rem, 6, " ctid:{s}", .{sl.ctid_repr}, ptr_st, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            var lbuf: [16]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, " lp#{d} ", .{sl.lp_index}) catch " lp ";
            rem = rows.left(rem, ltxt, meta, buf);
            rows.cut(
                rem,
                sl.key_repr,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "btree page inspector computes free hole percentage and counts dead tuples" {
    var bp: BtreePageInspector = .{
        .page_bytes = 8192,
        .free_hole_bytes = 2048,
        .slots = &.{
            .{ .lp_index = 1, .key_repr = "hi='2026-04-20'", .ctid_repr = "(0,1)", .state = .high_key },
            .{ .lp_index = 2, .key_repr = "key='2026-04-19'", .ctid_repr = "(81,4)", .state = .dead },
        },
    };
    try testing.expectEqual(@as(u8, 25), bp.freeHolePct());
    try testing.expectEqual(@as(usize, 1), bp.deadTupleCount());
    try testing.expect(bp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bp.selected);
    try testing.expect(bp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bp.takeJump());
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!bp.show_layout_bar);
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!bp.show_ctids);
    try testing.expect(bp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), bp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    bp.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, bp, "");
    try expectRender(testing.allocator, 1, 1, BtreePageInspector{}, "E");
}
