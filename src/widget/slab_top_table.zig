//! `SlabTopTable`: kernel SLUB/slab allocator cache table (`/proc/slabinfo`)
//! ranked by active objects, total cache footprint `KiB`, and packing `%`.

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

pub const SlabCacheRow = struct {
    cache_name: []const u8,
    active_objs: u32 = 0,
    obj_size_bytes: u16 = 192,
    cache_kib: u32 = 0,
    use_pct: u8 = 95,
    reclaimable: bool = true,
};

pub const SlabTopTable = struct {
    title: []const u8 = "Kernel SLUB Caches (/proc/slabinfo)",
    caches: []const SlabCacheRow = &.{},
    selected: usize = 0,
    shrink_requested: ?usize = null,
    show_obj_sizes: bool = true,
    show_use_pct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No kernel slab caches sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dense_success_style: Style = Style.default.withFg(.green),
    frag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bloat_danger_style: Style = Style.default.withFg(.red).withBold(),
    kib_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalSlabKib(self: SlabTopTable) u64 {
        var sum: u64 = 0;
        for (self.caches) |sc| {
            sum +|= sc.cache_kib;
        }
        return sum;
    }

    pub fn takeShrink(self: *SlabTopTable) ?usize {
        const req = self.shrink_requested;
        self.shrink_requested = null;
        return req;
    }

    pub fn handleKey(self: *SlabTopTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_obj_sizes = !self.show_obj_sizes;
            return true;
        }
        if (key.matches('u', .{})) {
            self.show_use_pct = !self.show_use_pct;
            return true;
        }
        const n = self.caches.len;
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
            self.shrink_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SlabTopTable, event: MouseEvent, area: Rect) bool {
        const n = self.caches.len;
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
            if (next == cur) self.shrink_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SlabTopTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.caches.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.dense_success_style.over(self.style);
        const frg_st = self.frag_warning_style.over(self.style);
        const blt_st = self.bloat_danger_style.over(self.style);
        const kib_st = self.kib_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} slabs | {d}K", .{ n, self.totalSlabKib() }, kib_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sc = self.caches[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = std.math.clamp(sc.use_pct, 0, 100);
            const use_st = if (pct < 55) blt_st else if (pct < 80) frg_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}K", .{sc.cache_kib}, kib_st, buf);
            if (self.show_use_pct) {
                rem = rows.rightFmt(rem, 6, " {d}%", .{pct}, use_st, buf);
            }
            if (self.show_obj_sizes) {
                rem = rows.rightFmt(rem, 6, " {d}*{d}B", .{ sc.active_objs, sc.obj_size_bytes }, meta, buf);
            }

            rem = rows.left(
                rem,
                if (sc.reclaimable) "[R] " else "[U] ",
                if (sc.reclaimable) ok_st else meta,
                buf,
            );

            rows.cut(
                rem,
                sc.cache_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "slab top table sums slab kib and toggles object sizes and use percent" {
    var stt: SlabTopTable = .{
        .caches = &.{
            .{ .cache_name = "dentry", .active_objs = 214000, .obj_size_bytes = 192, .cache_kib = 40125, .use_pct = 96, .reclaimable = true },
            .{ .cache_name = "kmalloc-2k", .active_objs = 6200, .obj_size_bytes = 2048, .cache_kib = 18400, .use_pct = 68, .reclaimable = false },
        },
    };
    try testing.expectEqual(@as(u64, 58525), stt.totalSlabKib());
    try testing.expect(stt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), stt.selected);
    try testing.expect(stt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), stt.takeShrink());
    try testing.expect(stt.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!stt.show_obj_sizes);
    try testing.expect(stt.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!stt.show_use_pct);
    try testing.expect(stt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), stt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    stt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, stt, "");
    try expectRender(testing.allocator, 1, 1, SlabTopTable{}, "N");
}
