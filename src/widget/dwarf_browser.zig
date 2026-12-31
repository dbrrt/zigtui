//! `DwarfBrowser`: DWARF debug-info DIE tree (`DW_TAG_subprogram`,
//! `DW_TAG_structure_type`) with byte size and source line mapping.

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

pub const DwarfDieRow = struct {
    die_offset: u32,
    tag: []const u8,
    name: []const u8,
    src_loc: []const u8 = "",
    byte_size: u16 = 0,
    depth: u8 = 0,
};

pub const DwarfBrowser = struct {
    unit_name: []const u8 = ".debug_info",
    dies: []const DwarfDieRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_locations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DWARF DIE entries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    name_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOpen(self: *DwarfBrowser) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *DwarfBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_locations = !self.show_locations;
            return true;
        }
        const n = self.dies.len;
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
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DwarfBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.dies.len;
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
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DwarfBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.dies.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tag_st = self.tag_accent_style.over(self.style);
        const nam_st = self.name_success_style.over(self.style);
        const loc_st = self.loc_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} DIEs", .{n}, loc_st, buf);
            rows.cut(hdr, self.unit_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const die = self.dies[idx];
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
            if (die.byte_size > 0) {
                rem = rows.rightFmt(rem, 4, " {d}B", .{die.byte_size}, meta, buf);
            }
            if (self.show_locations and die.src_loc.len > 0) {
                rem = rows.rightFmt(rem, 4, " @{s}", .{die.src_loc}, loc_st, buf);
            }

            var obuf: [16]u8 = undefined;
            const otxt = std.fmt.bufPrint(&obuf, "<0x{x:0>3}> ", .{die.die_offset}) catch "";
            rem = rows.left(rem, otxt, meta, buf);

            const indent: u16 = @min(@as(u16, @min(die.depth, 3)) * 2, rem.width);
            if (indent > 0) {
                rem = .init(rem.x + indent, y, rem.width - indent, 1);
            }
            rem = rows.left(rem, die.tag, tag_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rows.cut(
                rem,
                die.name,
                if (is_sel) self.selected_style.over(self.style) else nam_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dwarf browser navigates DIE tree and opens source line mapping" {
    var db: DwarfBrowser = .{
        .unit_name = ".debug_info (sauce.zig)",
        .dies = &.{
            .{ .die_offset = 0x02b, .tag = "DW_TAG_structure_type", .name = "Sauce", .src_loc = "L12", .byte_size = 32, .depth = 0 },
            .{ .die_offset = 0x041, .tag = "DW_TAG_member", .name = "temp_c", .src_loc = "L14", .byte_size = 4, .depth = 1 },
        },
    };
    try testing.expect(db.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), db.selected);
    try testing.expect(db.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expectEqual(@as(?usize, 1), db.takeOpen());
    try testing.expect(db.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!db.show_locations);
    try testing.expect(db.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), db.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    db.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, db, "");
    try expectRender(testing.allocator, 1, 1, DwarfBrowser{}, "N");
}
