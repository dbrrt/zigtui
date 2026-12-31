//! `CacheLineView`: struct and array cache-line occupancy map flagging
//! false-sharing hot fields and splits across `64B` cache-line boundaries.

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

pub const CacheFieldSharing = enum {
    cold,
    read_mostly,
    false_sharing,
    padding,
};

pub const CacheFieldSlot = struct {
    field_name: []const u8,
    offset_b: u16,
    size_b: u16,
    writer_thread: []const u8 = "",
    sharing: CacheFieldSharing = .cold,
};

pub const CacheLineView = struct {
    struct_name: []const u8 = "CacheLineMap",
    line_bytes: u16 = 64,
    fields: []const CacheFieldSlot = &.{},
    selected: usize = 0,
    align_requested: ?usize = null,
    show_map_strip: bool = true,
    show_threads: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No struct fields mapped",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cold_info_style: Style = Style.default.withFg(.cyan),
    read_success_style: Style = Style.default.withFg(.green),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    pad_muted_style: Style = Style.default.withDim(),
    boundary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn crossesBoundary(f: CacheFieldSlot, line_bytes: u16) bool {
        const lb: u32 = if (line_bytes == 0) 64 else line_bytes;
        if (f.size_b == 0) return false;
        const start_line: u32 = @as(u32, f.offset_b) / lb;
        const end_byte: u32 = @as(u32, f.offset_b) +| @as(u32, f.size_b) -| 1;
        const end_line: u32 = end_byte / lb;
        return end_line > start_line;
    }

    pub fn hazardCount(self: CacheLineView) usize {
        var count: usize = 0;
        for (self.fields) |f| {
            if (f.sharing == .false_sharing or crossesBoundary(f, self.line_bytes)) {
                count += 1;
            }
        }
        return count;
    }

    pub fn takeAlign(self: *CacheLineView) ?usize {
        const a = self.align_requested;
        self.align_requested = null;
        return a;
    }

    fn slotBadge(f: CacheFieldSlot, split: bool) []const u8 {
        if (f.sharing == .false_sharing) return "[✕ FALSE] ";
        if (split) return "[! SPLIT] ";
        return switch (f.sharing) {
            .read_mostly => "[✓ READ]  ",
            .cold => "[• COLD]  ",
            .padding => "[· PAD]   ",
            .false_sharing => "[✕ FALSE] ",
        };
    }

    fn slotGlyph(s: CacheFieldSharing) []const u8 {
        return switch (s) {
            .false_sharing => "█",
            .read_mostly => "▓",
            .cold => "▒",
            .padding => "░",
        };
    }

    pub fn handleKey(self: *CacheLineView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_map_strip = !self.show_map_strip;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_threads = !self.show_threads;
            return true;
        }
        const n = self.fields.len;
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
        if (key.is(.enter) or key.matches('a', .{})) {
            self.align_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CacheLineView, event: MouseEvent, area: Rect) bool {
        const n = self.fields.len;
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
            const hdr_rows: u16 = @intFromBool(has_hdr);
            const has_strip = self.show_map_strip and area.height > hdr_rows + 1;
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_strip));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.align_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CacheLineView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.fields.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cld_st = self.cold_info_style.over(self.style);
        const rd_st = self.read_success_style.over(self.style);
        const hot_st = self.hot_danger_style.over(self.style);
        const pad_st = self.pad_muted_style.over(self.style);
        const bnd_st = self.boundary_warning_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const lb: u16 = if (self.line_bytes == 0) 64 else self.line_bytes;
        const hz = self.hazardCount();

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}B line · {d} hazards",
                .{ lb, hz },
                if (hz > 0) hot_st else rd_st,
                buf,
            );
            rows.cut(hdr, self.struct_name, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_map_strip and cur_y + 1 < area.height) {
            const sy = area.y + cur_y;
            var max_end: u32 = lb;
            for (self.fields) |f| {
                const fe: u32 = @as(u32, f.offset_b) +| @as(u32, f.size_b);
                if (fe > max_end) max_end = fe;
            }
            const span: u32 = @max(max_end, 1);
            var cx: u16 = 0;
            while (cx < area.width) : (cx += 1) {
                _ = buf.setCell(area.x + cx, sy, "·", trk_st);
            }
            for (self.fields) |f| {
                if (f.size_b == 0) continue;
                const x0: u16 = @intCast((@as(u64, f.offset_b) * area.width) / span);
                const end_b: u32 = @as(u32, f.offset_b) +| @as(u32, f.size_b);
                var x1: u16 = @intCast(@min((@as(u64, end_b) * area.width) / span, area.width));
                if (x1 <= x0 and x0 < area.width) x1 = x0 + 1;
                const fst = switch (f.sharing) {
                    .false_sharing => hot_st,
                    .read_mostly => rd_st,
                    .cold => cld_st,
                    .padding => pad_st,
                };
                const gl = slotGlyph(f.sharing);
                var px: u16 = x0;
                while (px < x1 and px < area.width) : (px += 1) {
                    _ = buf.setCell(area.x + px, sy, gl, fst);
                }
            }
            var boundary: u32 = lb;
            while (boundary < span) : (boundary +|= lb) {
                const bx: u16 = @intCast(@min((@as(u64, boundary) * area.width) / span, area.width - 1));
                _ = buf.setCell(area.x + bx, sy, "│", bnd_st);
            }
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const f = self.fields[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const split = crossesBoundary(f, lb);
            const f_st = if (f.sharing == .false_sharing)
                hot_st
            else if (split)
                bnd_st
            else switch (f.sharing) {
                .read_mostly => rd_st,
                .cold => cld_st,
                .padding => pad_st,
                .false_sharing => hot_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_threads and f.writer_thread.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{f.writer_thread}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " +{d:>2}B/{d:>2}B", .{ f.offset_b, f.size_b }, meta, buf);

            rem = rows.left(rem, slotBadge(f, split), f_st, buf);
            rows.cut(
                rem,
                f.field_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cache line view flags false sharing and 64B boundary splits" {
    var cl: CacheLineView = .{
        .struct_name = "struct OvenQueue",
        .line_bytes = 64,
        .fields = &.{
            .{ .field_name = "head_seq", .offset_b = 0, .size_b = 8, .writer_thread = "prod-0", .sharing = .false_sharing },
            .{ .field_name = "tail_seq", .offset_b = 8, .size_b = 8, .writer_thread = "cons-1", .sharing = .false_sharing },
            .{ .field_name = "batch_buf", .offset_b = 56, .size_b = 16, .sharing = .cold },
        },
    };
    try testing.expect(CacheLineView.crossesBoundary(cl.fields[2], 64));
    try testing.expectEqual(@as(usize, 3), cl.hazardCount());
    try testing.expect(cl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cl.selected);
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expectEqual(@as(?usize, 1), cl.takeAlign());
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!cl.show_map_strip);
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cl.show_threads);
    try testing.expect(cl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), cl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    cl.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, cl, "");
    try expectRender(testing.allocator, 1, 1, CacheLineView{}, "N");
}
