//! `RelocationTable`: object-file relocations list (`R_X86_64_PLT32`,
//! `R_AARCH64_CALL26`) linking section offset, target symbol, and addend.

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

pub const RelocationEntry = struct {
    offset: u64,
    reloc_type: []const u8,
    symbol: []const u8,
    addend: i32 = 0,
};

pub const RelocationTable = struct {
    section_title: []const u8 = ".rela.text",
    entries: []const RelocationEntry = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_addends: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No relocations in section",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    type_accent_style: Style = Style.default.withFg(.magenta),
    sym_success_style: Style = Style.default.withFg(.green).withBold(),
    off_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeJump(self: *RelocationTable) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *RelocationTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_addends = !self.show_addends;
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
        if (key.is(.enter) or key.matches('g', .{})) {
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RelocationTable, event: MouseEvent, area: Rect) bool {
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
            const body = rows.below(area, @intFromBool(has_hdr));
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

    pub fn render(self: RelocationTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const typ_st = self.type_accent_style.over(self.style);
        const sym_st = self.sym_success_style.over(self.style);
        const off_st = self.off_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} relocs", .{n}, sym_st, buf);
            rows.cut(hdr, self.section_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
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
            if (self.show_addends) {
                const sign: []const u8 = if (en.addend >= 0) "+" else "-";
                const mag: u32 = @abs(en.addend);
                rem = rows.rightFmt(rem, 4, " {s}0x{x}", .{ sign, mag }, meta, buf);
            }

            var obuf: [20]u8 = undefined;
            const otxt = std.fmt.bufPrint(&obuf, "0x{x:0>4} ", .{en.offset}) catch "";
            rem = rows.left(rem, otxt, off_st, buf);

            var tbuf: [24]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s:<16} ", .{en.reloc_type}) catch en.reloc_type;
            rem = rows.left(rem, ttxt, typ_st, buf);

            rows.cut(
                rem,
                en.symbol,
                if (is_sel) self.selected_style.over(self.style) else sym_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "relocation table formats signed hex addends and jumps to symbol" {
    var rt: RelocationTable = .{
        .section_title = "sauce.o (.rela.text)",
        .entries = &.{
            .{ .offset = 0x0024, .reloc_type = "R_X86_64_PLT32", .symbol = "whiskBatch", .addend = -4 },
            .{ .offset = 0x004c, .reloc_type = "R_X86_64_PC32", .symbol = ".rodata.brix", .addend = 16 },
        },
    };
    try testing.expect(rt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rt.selected);
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expectEqual(@as(?usize, 1), rt.takeJump());
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!rt.show_addends);
    try testing.expect(rt.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rt, "");
    try expectRender(testing.allocator, 1, 1, RelocationTable{}, "N");
}
