//! `ImportOrganizer`: grouped import sorter previewing stdlib, external, and
//! local sections alongside reordered entries and unused-import removals.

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

pub const ImportGroup = enum {
    stdlib,
    external,
    local,
};

pub const ImportChange = enum {
    keep,
    reordered,
    unused_remove,
};

pub const OrganizedImport = struct {
    path: []const u8,
    alias: []const u8 = "",
    group: ImportGroup = .local,
    change: ImportChange = .keep,
};

pub const ImportOrganizer = struct {
    title: []const u8 = "Organize Imports",
    imports: []const OrganizedImport = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_groups: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No imports in file",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stdlib_info_style: Style = Style.default.withFg(.cyan),
    ext_accent_style: Style = Style.default.withFg(.magenta),
    local_success_style: Style = Style.default.withFg(.green),
    remove_danger_style: Style = Style.default.withFg(.red).withBold(),
    move_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn removedCount(self: ImportOrganizer) usize {
        var count: usize = 0;
        for (self.imports) |im| {
            if (im.change == .unused_remove) count += 1;
        }
        return count;
    }

    pub fn reorderedCount(self: ImportOrganizer) usize {
        var count: usize = 0;
        for (self.imports) |im| {
            if (im.change == .reordered) count += 1;
        }
        return count;
    }

    pub fn takeApply(self: *ImportOrganizer) bool {
        const a = self.apply_requested;
        self.apply_requested = false;
        return a;
    }

    pub fn groupTag(g: ImportGroup) []const u8 {
        return switch (g) {
            .stdlib => "std",
            .external => "ext",
            .local => "loc",
        };
    }

    pub fn handleKey(self: *ImportOrganizer, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('g', .{})) {
            self.show_groups = !self.show_groups;
            return true;
        }
        if (key.is(.enter) or key.matches('a', .{})) {
            self.apply_requested = true;
            return true;
        }
        const n = self.imports.len;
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
        return false;
    }

    pub fn handleMouse(self: *ImportOrganizer, event: MouseEvent, area: Rect) bool {
        const n = self.imports.len;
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
            if (has_hdr and event.row == area.y) {
                self.apply_requested = true;
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.apply_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ImportOrganizer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.imports.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const std_st = self.stdlib_info_style.over(self.style);
        const ext_st = self.ext_accent_style.over(self.style);
        const loc_st = self.local_success_style.over(self.style);
        const rem_st = self.remove_danger_style.over(self.style);
        const mov_st = self.move_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "-{d} unused ~{d} sorted",
                .{ self.removedCount(), self.reorderedCount() },
                mov_st,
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
            const im = self.imports[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const grp_st = switch (im.group) {
                .stdlib => std_st,
                .external => ext_st,
                .local => loc_st,
            };
            const chg_prefix = switch (im.change) {
                .keep => "  ",
                .reordered => "~ ",
                .unused_remove => "- ",
            };
            const chg_st = switch (im.change) {
                .keep => meta,
                .reordered => mov_st,
                .unused_remove => rem_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, chg_prefix, chg_st, buf);

            if (self.show_groups) {
                var gbuf: [12]u8 = undefined;
                const gtxt = std.fmt.bufPrint(&gbuf, "[{s}] ", .{groupTag(im.group)}) catch "";
                rem = rows.left(rem, gtxt, grp_st, buf);
            }

            var ibuf: [96]u8 = undefined;
            const itxt = if (im.alias.len > 0)
                std.fmt.bufPrint(&ibuf, "const {s} = @import(\"{s}\");", .{ im.alias, im.path }) catch im.path
            else
                std.fmt.bufPrint(&ibuf, "@import(\"{s}\");", .{im.path}) catch im.path;

            const line_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (im.change == .unused_remove)
                rem_st
            else
                self.label_style.over(self.style);

            rows.cut(rem, itxt, line_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "import organizer classifies stdlib, external, and unused imports" {
    var io: ImportOrganizer = .{
        .imports = &.{
            .{ .alias = "std", .path = "std", .group = .stdlib, .change = .keep },
            .{ .alias = "spice", .path = "spice_rack", .group = .external, .change = .reordered },
            .{ .alias = "old_roux", .path = "./roux_v1.zig", .group = .local, .change = .unused_remove },
        },
    };
    try testing.expectEqual(@as(usize, 1), io.removedCount());
    try testing.expectEqual(@as(usize, 1), io.reorderedCount());
    try testing.expect(io.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), io.selected);
    try testing.expect(io.handleKey(.{ .code = .enter }));
    try testing.expect(io.takeApply());
    try testing.expect(io.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!io.show_groups);
    try testing.expect(io.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), io.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    io.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, io, "");
    try expectRender(testing.allocator, 1, 1, ImportOrganizer{}, "N");
}
