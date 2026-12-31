//! `LinkerMapView`: linker map treemap strip and table attributing final binary
//! bytes to archives, object files, and ELF/Mach-O sections.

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

pub const LinkerSectionEntry = struct {
    unit_name: []const u8,
    section: []const u8 = ".text",
    size_kb: u32 = 0,
    share_pct: u8 = 0,
};

pub const LinkerMapView = struct {
    binary_name: []const u8 = "a.out",
    entries: []const LinkerSectionEntry = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_strip: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No linker map symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    text_info_style: Style = Style.default.withFg(.cyan).withBold(),
    rodata_accent_style: Style = Style.default.withFg(.magenta),
    data_warning_style: Style = Style.default.withFg(.yellow),
    other_success_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalSizeKb(self: LinkerMapView) u64 {
        var sum: u64 = 0;
        for (self.entries) |e| {
            sum +|= e.size_kb;
        }
        return sum;
    }

    pub fn takeInspect(self: *LinkerMapView) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    fn entryStyle(self: LinkerMapView, idx: usize) Style {
        return switch (idx % 4) {
            0 => self.text_info_style.over(self.style),
            1 => self.rodata_accent_style.over(self.style),
            2 => self.data_warning_style.over(self.style),
            else => self.other_success_style.over(self.style),
        };
    }

    fn stripGlyph(idx: usize) []const u8 {
        return switch (idx % 4) {
            0 => "█",
            1 => "▓",
            2 => "▒",
            else => "░",
        };
    }

    pub fn handleKey(self: *LinkerMapView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_strip = !self.show_strip;
            return true;
        }
        const n = self.entries.len;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LinkerMapView, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            const has_strip = self.show_strip and area.height > hdr_rows + 1;
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_strip));
            const body = rows.below(area, top_rows);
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

    pub fn render(self: LinkerMapView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const trk_st = self.track_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}KB · {d} units",
                .{ self.totalSizeKb(), n },
                self.text_info_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.binary_name, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_strip and cur_y + 1 < area.height) {
            const sy = area.y + cur_y;
            var cx: u16 = 0;
            while (cx < area.width) : (cx += 1) {
                _ = buf.setCell(area.x + cx, sy, "░", trk_st);
            }
            var pos: u16 = 0;
            for (self.entries, 0..) |en, i| {
                if (pos >= area.width) break;
                const pct: u32 = @min(en.share_pct, 100);
                var seg_w: u16 = @intCast((pct * area.width) / 100);
                if (seg_w == 0 and pct > 0) seg_w = 1;
                const end_x: u16 = @min(pos +| seg_w, area.width);
                const st = self.entryStyle(i);
                const gl = stripGlyph(i);
                while (pos < end_x) : (pos += 1) {
                    _ = buf.setCell(area.x + pos, sy, gl, st);
                }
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
            const en = self.entries[idx];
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
            rem = rows.rightFmt(
                rem,
                4,
                " {d:>4}KB ({d:>2}%)",
                .{ en.size_kb, @min(en.share_pct, 100) },
                meta,
                buf,
            );

            var sbuf: [20]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[{s:<7}] ", .{en.section}) catch en.section;
            rem = rows.left(rem, stxt, self.entryStyle(idx), buf);
            rows.cut(
                rem,
                en.unit_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "linker map view sums binary section sizes and toggles treemap strip" {
    var lm: LinkerMapView = .{
        .binary_name = "bistro-server",
        .entries = &.{
            .{ .unit_name = "libsauce.a(whisk.o)", .section = ".text", .size_kb = 420, .share_pct = 60 },
            .{ .unit_name = "libmenu.a(lut.o)", .section = ".rodata", .size_kb = 280, .share_pct = 40 },
        },
    };
    try testing.expectEqual(@as(u64, 700), lm.totalSizeKb());
    try testing.expect(lm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lm.selected);
    try testing.expect(lm.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), lm.takeInspect());
    try testing.expect(lm.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!lm.show_strip);
    try testing.expect(lm.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), lm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    lm.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, lm, "");
    try expectRender(testing.allocator, 1, 1, LinkerMapView{}, "N");
}
