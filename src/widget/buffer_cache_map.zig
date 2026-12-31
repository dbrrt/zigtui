//! `BufferCacheMap`: shared buffer-pool breakdown showing dirty pages, pinned
//! count, cache hit ratio `%`, and top cached relations.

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

pub const CachedRelationRow = struct {
    relation_name: []const u8,
    cached_mb: u32 = 512,
    dirty_pct: u8 = 4,
    pinned_buffers: u16 = 2,
};

pub const BufferCacheMap = struct {
    pool_title: []const u8 = "Shared Buffers (16 GiB)",
    hit_ratio_bp: u16 = 9940,
    relations: []const CachedRelationRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_dirty_pct: bool = true,
    show_pinned: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cached relations sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cold_danger_style: Style = Style.default.withFg(.red).withBold(),
    rel_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCachedMb(self: BufferCacheMap) u64 {
        var sum: u64 = 0;
        for (self.relations) |rl| sum +|= rl.cached_mb;
        return sum;
    }

    pub fn takeInspect(self: *BufferCacheMap) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *BufferCacheMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_dirty_pct = !self.show_dirty_pct;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_pinned = !self.show_pinned;
            return true;
        }
        const n = self.relations.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BufferCacheMap, event: MouseEvent, area: Rect) bool {
        const n = self.relations.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BufferCacheMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.relations.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hit_st = self.hit_success_style.over(self.style);
        const drt_st = self.dirty_warning_style.over(self.style);
        const cld_st = self.cold_danger_style.over(self.style);
        const rel_st = self.rel_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const bp: u32 = @min(self.hit_ratio_bp, 10000);
            hdr = rows.rightFmt(
                hdr,
                6,
                "hit {d}.{d:>02}%",
                .{ bp / 100, bp % 100 },
                if (bp < 9500) cld_st else hit_st,
                buf,
            );
            rows.cut(hdr, self.pool_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.relations[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const dirty = @min(rl.dirty_pct, 100);
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_pinned) {
                rem = rows.rightFmt(rem, 6, " pin:{d}", .{rl.pinned_buffers}, meta, buf);
            }
            if (self.show_dirty_pct) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " drt:{d}%",
                    .{dirty},
                    if (dirty >= 20) drt_st else hit_st,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 6, " {d}MB", .{rl.cached_mb}, rel_st, buf);

            rows.cut(
                rem,
                rl.relation_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "buffer cache map sums cached megabytes and toggles dirty and pinned readouts" {
    var bc: BufferCacheMap = .{
        .relations = &.{
            .{ .relation_name = "orders_pkey", .cached_mb = 2400, .dirty_pct = 8, .pinned_buffers = 14 },
            .{ .relation_name = "kitchen_tickets", .cached_mb = 1800, .dirty_pct = 24, .pinned_buffers = 5 },
        },
    };
    try testing.expectEqual(@as(u64, 4200), bc.totalCachedMb());
    try testing.expect(bc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bc.selected);
    try testing.expect(bc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bc.takeInspect());
    try testing.expect(bc.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!bc.show_dirty_pct);
    try testing.expect(bc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!bc.show_pinned);
    try testing.expect(bc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bc, "");
    try expectRender(testing.allocator, 1, 1, BufferCacheMap{}, "N");
}
